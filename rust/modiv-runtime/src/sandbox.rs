use crate::crypto::verify_sha256_pin;
use crate::protocol::{compute_json_patch, JsonPatchOp, ModivManifest};
use serde::Serialize;
use serde_json::{json, Value};
use std::collections::HashMap;
use thiserror::Error;
use wasmi::{Caller, Config, Engine, Instance, Linker, Memory, Module, Store, StoreLimits, StoreLimitsBuilder, TypedFunc};

#[derive(Debug, Error)]
pub enum SandboxError {
    #[error("invalid manifest json: {0}")]
    InvalidManifest(String),
    #[error("sha256 verification failed: {0}")]
    Sha256Failed(String),
    #[error("wasm module compile failed: {0}")]
    CompileFailed(String),
    #[error("wasm instantiation failed (possible undeclared capability import): {0}")]
    InstantiateFailed(String),
    #[error("missing required guest export `{0}`")]
    MissingExport(String),
    #[error("plugin not loaded: {0}")]
    PluginNotFound(String),
    #[error("guest execution trapped: {0}")]
    Trap(String),
    #[error("guest memory access error: {0}")]
    MemoryError(String),
    #[error("invalid guest response json: {0}")]
    InvalidGuestResponse(String),
}

pub struct HostState {
    pub limits: StoreLimits,
    pub vault: HashMap<String, String>,
    pub last_clipboard_write: Option<(String, bool)>,
    pub registered_hotkeys: Vec<(String, String)>,
}

impl HostState {
    fn new(max_memory_bytes: usize) -> Self {
        let limits = StoreLimitsBuilder::new()
            .memory_size(max_memory_bytes)
            .build();
        Self {
            limits,
            vault: HashMap::new(),
            last_clipboard_write: None,
            registered_hotkeys: Vec::new(),
        }
    }
}

#[derive(Debug, Clone, Serialize)]
pub struct PluginMetrics {
    pub plugin_id: String,
    pub sha256: String,
    pub memory_bytes: usize,
    pub max_memory_bytes: usize,
    pub last_fuel_consumed: u64,
    pub max_fuel: u64,
    pub total_calls: u64,
}

#[derive(Debug, Clone, Serialize)]
pub struct CallOutput {
    pub raw_response: Value,
    pub tree: Option<Value>,
    pub patch: Vec<JsonPatchOp>,
    pub fuel_consumed: u64,
    pub memory_bytes: usize,
}

struct LoadedPlugin {
    manifest: ModivManifest,
    sha256: String,
    store: Store<HostState>,
    instance: Instance,
    memory: Memory,
    alloc_fn: TypedFunc<i32, i32>,
    free_fn: TypedFunc<(i32, i32), ()>,
    handle_fn: TypedFunc<(i32, i32), u64>,
    last_trees: HashMap<String, Value>,
    last_fuel_consumed: u64,
    total_calls: u64,
}

pub struct ModivRuntime {
    engine: Engine,
    plugins: HashMap<String, LoadedPlugin>,
}

impl Default for ModivRuntime {
    fn default() -> Self {
        Self::new()
    }
}

impl ModivRuntime {
    pub fn new() -> Self {
        let mut config = Config::default();
        config.consume_fuel(true);
        let engine = Engine::new(&config);
        Self {
            engine,
            plugins: HashMap::new(),
        }
    }

    pub fn load_plugin(
        &mut self,
        manifest_json: &str,
        wasm_bytes: &[u8],
        expected_sha256_hex: Option<&str>,
    ) -> Result<(String, String), SandboxError> {
        let manifest: ModivManifest = serde_json::from_str(manifest_json)
            .map_err(|e| SandboxError::InvalidManifest(e.to_string()))?;

        let sha256 = verify_sha256_pin(wasm_bytes, expected_sha256_hex.unwrap_or(""))
            .map_err(|e| SandboxError::Sha256Failed(e.to_string()))?;

        let module = Module::new(&self.engine, wasm_bytes)
            .map_err(|e| SandboxError::CompileFailed(e.to_string()))?;

        let max_memory_bytes = manifest.resource_limits.effective_memory_bytes();
        let mut store = Store::new(&self.engine, HostState::new(max_memory_bytes));
        store.limiter(|state| &mut state.limits);
        store
            .set_fuel(manifest.resource_limits.max_fuel)
            .map_err(|e| SandboxError::Trap(e.to_string()))?;

        let mut linker = Linker::<HostState>::new(&self.engine);
        bind_declared_capabilities(&mut linker, &manifest.capabilities)?;

        let pre = linker
            .instantiate(&mut store, &module)
            .map_err(|e| SandboxError::InstantiateFailed(e.to_string()))?;
        let instance = pre
            .start(&mut store)
            .map_err(|e| SandboxError::InstantiateFailed(e.to_string()))?;

        let memory = instance
            .get_memory(&store, "memory")
            .ok_or_else(|| SandboxError::MissingExport("memory".to_string()))?;
        let alloc_fn = instance
            .get_typed_func::<i32, i32>(&store, "modiv_alloc")
            .map_err(|_| SandboxError::MissingExport("modiv_alloc".to_string()))?;
        let free_fn = instance
            .get_typed_func::<(i32, i32), ()>(&store, "modiv_free")
            .map_err(|_| SandboxError::MissingExport("modiv_free".to_string()))?;
        let handle_fn = instance
            .get_typed_func::<(i32, i32), u64>(&store, "modiv_handle")
            .map_err(|_| SandboxError::MissingExport("modiv_handle".to_string()))?;

        let plugin_id = manifest.id.clone();
        self.plugins.insert(
            plugin_id.clone(),
            LoadedPlugin {
                manifest,
                sha256: sha256.clone(),
                store,
                instance,
                memory,
                alloc_fn,
                free_fn,
                handle_fn,
                last_trees: HashMap::new(),
                last_fuel_consumed: 0,
                total_calls: 0,
            },
        );

        Ok((plugin_id, sha256))
    }

    pub fn unload_plugin(&mut self, plugin_id: &str) -> Result<(), SandboxError> {
        self.plugins
            .remove(plugin_id)
            .map(|_| ())
            .ok_or_else(|| SandboxError::PluginNotFound(plugin_id.to_string()))
    }

    pub fn render(
        &mut self,
        plugin_id: &str,
        surface: &str,
        context_json: &str,
    ) -> Result<CallOutput, SandboxError> {
        let context: Value = serde_json::from_str(context_json).unwrap_or_else(|_| json!({}));
        let request = json!({
            "op": "render",
            "surface": surface,
            "context": context
        });
        self.invoke_plugin(plugin_id, surface, &request)
    }

    pub fn dispatch_action(
        &mut self,
        plugin_id: &str,
        action_json: &str,
    ) -> Result<CallOutput, SandboxError> {
        let mut parsed: Value = serde_json::from_str(action_json)
            .map_err(|e| SandboxError::InvalidManifest(format!("invalid action json: {e}")))?;
        let surface = parsed
            .get("surface")
            .and_then(Value::as_str)
            .unwrap_or("command_bar")
            .to_string();
        let action_id = parsed
            .get("action_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_string();
        let payload = parsed
            .get_mut("payload")
            .map(Value::take)
            .unwrap_or_else(|| json!({}));
        let request = json!({
            "op": "action",
            "surface": surface,
            "action_id": action_id,
            "payload": payload
        });
        self.invoke_plugin(plugin_id, &surface, &request)
    }

    pub fn push_event(
        &mut self,
        plugin_id: &str,
        event_json: &str,
    ) -> Result<CallOutput, SandboxError> {
        let parsed: Value = serde_json::from_str(event_json)
            .map_err(|e| SandboxError::InvalidManifest(format!("invalid event json: {e}")))?;
        let surface = parsed
            .get("surface")
            .and_then(Value::as_str)
            .unwrap_or("command_bar")
            .to_string();
        let request = json!({
            "op": "event",
            "surface": surface,
            "event": parsed
        });
        self.invoke_plugin(plugin_id, &surface, &request)
    }

    pub fn last_clipboard_write(&self, plugin_id: &str) -> Option<(String, bool)> {
        self.plugins
            .get(plugin_id)
            .and_then(|p| p.store.data().last_clipboard_write.clone())
    }

    pub fn metrics(&self, plugin_id: Option<&str>) -> Result<Vec<PluginMetrics>, SandboxError> {
        if let Some(id) = plugin_id.filter(|s| !s.is_empty()) {
            let plugin = self
                .plugins
                .get(id)
                .ok_or_else(|| SandboxError::PluginNotFound(id.to_string()))?;
            Ok(vec![plugin_metrics(plugin)])
        } else {
            Ok(self.plugins.values().map(plugin_metrics).collect())
        }
    }

    fn invoke_plugin(
        &mut self,
        plugin_id: &str,
        surface: &str,
        request: &Value,
    ) -> Result<CallOutput, SandboxError> {
        let plugin = self
            .plugins
            .get_mut(plugin_id)
            .ok_or_else(|| SandboxError::PluginNotFound(plugin_id.to_string()))?;

        let max_fuel = plugin.manifest.resource_limits.max_fuel;
        plugin
            .store
            .set_fuel(max_fuel)
            .map_err(|e| SandboxError::Trap(e.to_string()))?;

        let req_bytes = serde_json::to_vec(request)
            .map_err(|e| SandboxError::InvalidGuestResponse(e.to_string()))?;
        let req_len = req_bytes.len() as i32;

        let req_ptr = plugin
            .alloc_fn
            .call(&mut plugin.store, req_len)
            .map_err(|e| SandboxError::Trap(e.to_string()))?;

        plugin
            .memory
            .write(&mut plugin.store, req_ptr as usize, &req_bytes)
            .map_err(|e| SandboxError::MemoryError(e.to_string()))?;

        let packed = plugin
            .handle_fn
            .call(&mut plugin.store, (req_ptr, req_len))
            .map_err(|e| SandboxError::Trap(e.to_string()))?;

        let _ = plugin.free_fn.call(&mut plugin.store, (req_ptr, req_len));

        let out_ptr = (packed >> 32) as usize;
        let out_len = (packed & 0xFFFF_FFFF) as usize;
        let mut out_bytes = vec![0u8; out_len];
        plugin
            .memory
            .read(&plugin.store, out_ptr, &mut out_bytes)
            .map_err(|e| SandboxError::MemoryError(e.to_string()))?;
        let _ = plugin
            .free_fn
            .call(&mut plugin.store, (out_ptr as i32, out_len as i32));

        let remaining_fuel = plugin.store.get_fuel().unwrap_or(0);
        let fuel_consumed = max_fuel.saturating_sub(remaining_fuel);
        plugin.last_fuel_consumed = fuel_consumed;
        plugin.total_calls += 1;

        let memory_bytes = plugin.memory.data_size(&plugin.store);
        let _ = &plugin.instance;

        let raw_response: Value = serde_json::from_slice(&out_bytes)
            .map_err(|e| SandboxError::InvalidGuestResponse(e.to_string()))?;

        let tree = raw_response.get("tree").cloned();
        let patch = if let Some(new_tree) = &tree {
            let old_tree = plugin
                .last_trees
                .get(surface)
                .cloned()
                .unwrap_or_else(|| json!({}));
            let diff = compute_json_patch(&old_tree, new_tree);
            plugin
                .last_trees
                .insert(surface.to_string(), new_tree.clone());
            diff
        } else {
            Vec::new()
        };

        Ok(CallOutput {
            raw_response,
            tree,
            patch,
            fuel_consumed,
            memory_bytes,
        })
    }
}

fn plugin_metrics(plugin: &LoadedPlugin) -> PluginMetrics {
    PluginMetrics {
        plugin_id: plugin.manifest.id.clone(),
        sha256: plugin.sha256.clone(),
        memory_bytes: plugin.memory.data_size(&plugin.store),
        max_memory_bytes: plugin.manifest.resource_limits.effective_memory_bytes(),
        last_fuel_consumed: plugin.last_fuel_consumed,
        max_fuel: plugin.manifest.resource_limits.max_fuel,
        total_calls: plugin.total_calls,
    }
}

fn bind_declared_capabilities(
    linker: &mut Linker<HostState>,
    capabilities: &[String],
) -> Result<(), SandboxError> {
    if capabilities.iter().any(|c| c == "cap:clipboard.readwrite") {
        linker
            .func_wrap(
                "modiv_host",
                "clipboard_write",
                |mut caller: Caller<'_, HostState>, ptr: i32, len: i32, plain_only: i32| -> i32 {
                    let Some(mem) = caller.get_export("memory").and_then(|e| e.into_memory()) else {
                        return -1;
                    };
                    if ptr < 0 || len < 0 {
                        return -2;
                    }
                    let mut buf = vec![0u8; len as usize];
                    if mem.read(&caller, ptr as usize, &mut buf).is_err() {
                        return -3;
                    }
                    let Ok(text) = String::from_utf8(buf) else {
                        return -4;
                    };
                    caller.data_mut().last_clipboard_write = Some((text, plain_only != 0));
                    0
                },
            )
            .map_err(|e| SandboxError::InstantiateFailed(e.to_string()))?;
    }

    if capabilities.iter().any(|c| c == "cap:hotkey.global") {
        linker
            .func_wrap(
                "modiv_host",
                "hotkey_register",
                |mut caller: Caller<'_, HostState>,
                 shortcut_ptr: i32,
                 shortcut_len: i32,
                 action_ptr: i32,
                 action_len: i32|
                 -> i32 {
                    let Some(mem) = caller.get_export("memory").and_then(|e| e.into_memory()) else {
                        return -1;
                    };
                    let mut s_buf = vec![0u8; shortcut_len.max(0) as usize];
                    let mut a_buf = vec![0u8; action_len.max(0) as usize];
                    if mem.read(&caller, shortcut_ptr as usize, &mut s_buf).is_err()
                        || mem.read(&caller, action_ptr as usize, &mut a_buf).is_err()
                    {
                        return -2;
                    }
                    let (Ok(shortcut), Ok(action_id)) =
                        (String::from_utf8(s_buf), String::from_utf8(a_buf))
                    else {
                        return -3;
                    };
                    caller
                        .data_mut()
                        .registered_hotkeys
                        .push((shortcut, action_id));
                    0
                },
            )
            .map_err(|e| SandboxError::InstantiateFailed(e.to_string()))?;
    }

    if capabilities.iter().any(|c| c == "cap:vault.kv") {
        linker
            .func_wrap(
                "modiv_host",
                "vault_set",
                |mut caller: Caller<'_, HostState>,
                 k_ptr: i32,
                 k_len: i32,
                 v_ptr: i32,
                 v_len: i32|
                 -> i32 {
                    let Some(mem) = caller.get_export("memory").and_then(|e| e.into_memory()) else {
                        return -1;
                    };
                    let mut k_buf = vec![0u8; k_len.max(0) as usize];
                    let mut v_buf = vec![0u8; v_len.max(0) as usize];
                    if mem.read(&caller, k_ptr as usize, &mut k_buf).is_err()
                        || mem.read(&caller, v_ptr as usize, &mut v_buf).is_err()
                    {
                        return -2;
                    }
                    let (Ok(k), Ok(v)) = (String::from_utf8(k_buf), String::from_utf8(v_buf)) else {
                        return -3;
                    };
                    caller.data_mut().vault.insert(k, v);
                    0
                },
            )
            .map_err(|e| SandboxError::InstantiateFailed(e.to_string()))?;
    }

    Ok(())
}
