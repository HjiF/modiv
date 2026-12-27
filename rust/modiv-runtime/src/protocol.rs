use serde::{Deserialize, Serialize};
use serde_json::Value;

pub const DEFAULT_MAX_MEMORY_MB: u32 = 16;
pub const HARD_MAX_MEMORY_MB: u32 = 64;
pub const DEFAULT_MAX_FUEL: u64 = 5_000_000;
pub const DEFAULT_TIMEOUT_MS: u32 = 500;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ResourceLimits {
    #[serde(default = "default_max_memory_mb")]
    pub max_memory_mb: u32,
    #[serde(default = "default_max_fuel")]
    pub max_fuel: u64,
    #[serde(default = "default_timeout_ms")]
    pub timeout_ms: u32,
}

fn default_max_memory_mb() -> u32 {
    DEFAULT_MAX_MEMORY_MB
}

fn default_max_fuel() -> u64 {
    DEFAULT_MAX_FUEL
}

fn default_timeout_ms() -> u32 {
    DEFAULT_TIMEOUT_MS
}

impl Default for ResourceLimits {
    fn default() -> Self {
        Self {
            max_memory_mb: DEFAULT_MAX_MEMORY_MB,
            max_fuel: DEFAULT_MAX_FUEL,
            timeout_ms: DEFAULT_TIMEOUT_MS,
        }
    }
}

impl ResourceLimits {
    pub fn effective_memory_bytes(&self) -> usize {
        let mb = self.max_memory_mb.clamp(1, HARD_MAX_MEMORY_MB) as usize;
        mb * 1024 * 1024
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PreferenceField {
    pub key: String,
    pub label: String,
    pub kind: String,
    #[serde(default)]
    pub default: Value,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ModivManifest {
    pub id: String,
    #[serde(default)]
    pub name: String,
    #[serde(default)]
    pub version: String,
    #[serde(default)]
    pub capabilities: Vec<String>,
    #[serde(default)]
    pub network_policy: Vec<String>,
    #[serde(default)]
    pub resource_limits: ResourceLimits,
    #[serde(default)]
    pub surfaces: Vec<String>,
    #[serde(default)]
    pub preferences: Vec<PreferenceField>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct JsonPatchOp {
    pub op: String,
    pub path: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub value: Option<Value>,
}

fn escape_pointer_token(token: &str) -> String {
    token.replace('~', "~0").replace('/', "~1")
}

fn join_pointer(base: &str, token: &str) -> String {
    format!("{base}/{}", escape_pointer_token(token))
}

/// Compute an RFC 6902 JSON Patch transforming `old` into `new`.
pub fn compute_json_patch(old: &Value, new: &Value) -> Vec<JsonPatchOp> {
    let mut ops = Vec::new();
    diff_recursive(old, new, "", &mut ops);
    ops
}

fn diff_recursive(old: &Value, new: &Value, path: &str, ops: &mut Vec<JsonPatchOp>) {
    if old == new {
        return;
    }

    match (old, new) {
        (Value::Object(old_map), Value::Object(new_map)) => {
            for key in old_map.keys() {
                if !new_map.contains_key(key) {
                    ops.push(JsonPatchOp {
                        op: "remove".to_string(),
                        path: join_pointer(path, key),
                        value: None,
                    });
                }
            }
            for (key, new_val) in new_map {
                let child_path = join_pointer(path, key);
                match old_map.get(key) {
                    Some(old_val) => diff_recursive(old_val, new_val, &child_path, ops),
                    None => ops.push(JsonPatchOp {
                        op: "add".to_string(),
                        path: child_path,
                        value: Some(new_val.clone()),
                    }),
                }
            }
        }
        (Value::Array(old_arr), Value::Array(new_arr)) => {
            let common = old_arr.len().min(new_arr.len());
            for i in 0..common {
                let child_path = format!("{path}/{i}");
                diff_recursive(&old_arr[i], &new_arr[i], &child_path, ops);
            }
            if new_arr.len() > old_arr.len() {
                for (i, item) in new_arr.iter().enumerate().skip(old_arr.len()) {
                    ops.push(JsonPatchOp {
                        op: "add".to_string(),
                        path: format!("{path}/{i}"),
                        value: Some(item.clone()),
                    });
                }
            } else if old_arr.len() > new_arr.len() {
                for i in (new_arr.len()..old_arr.len()).rev() {
                    ops.push(JsonPatchOp {
                        op: "remove".to_string(),
                        path: format!("{path}/{i}"),
                        value: None,
                    });
                }
            }
        }
        _ => {
            ops.push(JsonPatchOp {
                op: "replace".to_string(),
                path: path.to_string(),
                value: Some(new.clone()),
            });
        }
    }
}
