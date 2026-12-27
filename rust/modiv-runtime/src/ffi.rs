use crate::crypto::{
    ed25519_generate_keypair_hex, ed25519_sign_hex, ed25519_verify_hex, sha256_hex,
};
use crate::protocol::compute_json_patch;
use crate::sandbox::{CallOutput, ModivRuntime};
use serde_json::{json, Value};
use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::slice;

pub struct ModivRuntimeHandle {
    runtime: ModivRuntime,
}

fn to_c_string(val: Value) -> *mut c_char {
    let s = serde_json::to_string(&val).unwrap_or_else(|_| "{\"ok\":false}".to_string());
    CString::new(s)
        .unwrap_or_else(|_| CString::new("{\"ok\":false}").expect("static json"))
        .into_raw()
}

fn err_json(msg: impl Into<String>) -> *mut c_char {
    to_c_string(json!({ "ok": false, "error": msg.into() }))
}

unsafe fn cstr_to_str<'a>(ptr: *const c_char) -> Option<&'a str> {
    if ptr.is_null() {
        return None;
    }
    CStr::from_ptr(ptr).to_str().ok()
}

fn call_output_to_json(out: CallOutput) -> *mut c_char {
    let ok = out
        .raw_response
        .get("ok")
        .and_then(Value::as_bool)
        .unwrap_or(true);
    if !ok {
        let err = out
            .raw_response
            .get("error")
            .and_then(Value::as_str)
            .unwrap_or("plugin error");
        return err_json(err);
    }
    to_c_string(json!({
        "ok": true,
        "tree": out.tree,
        "patch": out.patch,
        "fuel_consumed": out.fuel_consumed,
        "memory_bytes": out.memory_bytes,
        "meta": out.raw_response
    }))
}

#[no_mangle]
pub extern "C" fn modiv_runtime_create() -> *mut ModivRuntimeHandle {
    Box::into_raw(Box::new(ModivRuntimeHandle {
        runtime: ModivRuntime::new(),
    }))
}

#[no_mangle]
pub unsafe extern "C" fn modiv_runtime_destroy(handle: *mut ModivRuntimeHandle) {
    if !handle.is_null() {
        let _ = Box::from_raw(handle);
    }
}

#[no_mangle]
pub unsafe extern "C" fn modiv_runtime_load_plugin(
    handle: *mut ModivRuntimeHandle,
    manifest_json: *const c_char,
    wasm_bytes: *const u8,
    wasm_len: usize,
    expected_sha256_hex: *const c_char,
) -> *mut c_char {
    let Some(h) = handle.as_mut() else {
        return err_json("null runtime handle");
    };
    let Some(manifest_str) = cstr_to_str(manifest_json) else {
        return err_json("invalid manifest_json pointer");
    };
    if wasm_bytes.is_null() || wasm_len == 0 {
        return err_json("empty wasm_bytes");
    }
    let bytes = slice::from_raw_parts(wasm_bytes, wasm_len);
    let pin = cstr_to_str(expected_sha256_hex);

    match h.runtime.load_plugin(manifest_str, bytes, pin) {
        Ok((plugin_id, sha256)) => to_c_string(json!({
            "ok": true,
            "plugin_id": plugin_id,
            "sha256": sha256
        })),
        Err(e) => err_json(e.to_string()),
    }
}

#[no_mangle]
pub unsafe extern "C" fn modiv_runtime_unload_plugin(
    handle: *mut ModivRuntimeHandle,
    plugin_id: *const c_char,
) -> *mut c_char {
    let Some(h) = handle.as_mut() else {
        return err_json("null runtime handle");
    };
    let Some(id) = cstr_to_str(plugin_id) else {
        return err_json("invalid plugin_id");
    };
    match h.runtime.unload_plugin(id) {
        Ok(()) => to_c_string(json!({ "ok": true, "plugin_id": id })),
        Err(e) => err_json(e.to_string()),
    }
}

#[no_mangle]
pub unsafe extern "C" fn modiv_runtime_render(
    handle: *mut ModivRuntimeHandle,
    plugin_id: *const c_char,
    surface: *const c_char,
    context_json: *const c_char,
) -> *mut c_char {
    let Some(h) = handle.as_mut() else {
        return err_json("null runtime handle");
    };
    let Some(id) = cstr_to_str(plugin_id) else {
        return err_json("invalid plugin_id");
    };
    let surface_str = cstr_to_str(surface).unwrap_or("command_bar");
    let ctx_str = cstr_to_str(context_json).unwrap_or("{}");
    match h.runtime.render(id, surface_str, ctx_str) {
        Ok(out) => call_output_to_json(out),
        Err(e) => err_json(e.to_string()),
    }
}

#[no_mangle]
pub unsafe extern "C" fn modiv_runtime_dispatch_action(
    handle: *mut ModivRuntimeHandle,
    plugin_id: *const c_char,
    action_json: *const c_char,
) -> *mut c_char {
    let Some(h) = handle.as_mut() else {
        return err_json("null runtime handle");
    };
    let Some(id) = cstr_to_str(plugin_id) else {
        return err_json("invalid plugin_id");
    };
    let Some(act_str) = cstr_to_str(action_json) else {
        return err_json("invalid action_json");
    };
    match h.runtime.dispatch_action(id, act_str) {
        Ok(out) => call_output_to_json(out),
        Err(e) => err_json(e.to_string()),
    }
}

#[no_mangle]
pub unsafe extern "C" fn modiv_runtime_push_event(
    handle: *mut ModivRuntimeHandle,
    plugin_id: *const c_char,
    event_json: *const c_char,
) -> *mut c_char {
    let Some(h) = handle.as_mut() else {
        return err_json("null runtime handle");
    };
    let Some(id) = cstr_to_str(plugin_id) else {
        return err_json("invalid plugin_id");
    };
    let Some(evt_str) = cstr_to_str(event_json) else {
        return err_json("invalid event_json");
    };
    match h.runtime.push_event(id, evt_str) {
        Ok(out) => call_output_to_json(out),
        Err(e) => err_json(e.to_string()),
    }
}

#[no_mangle]
pub unsafe extern "C" fn modiv_runtime_metrics(
    handle: *mut ModivRuntimeHandle,
    plugin_id: *const c_char,
) -> *mut c_char {
    let Some(h) = handle.as_ref() else {
        return err_json("null runtime handle");
    };
    let id = cstr_to_str(plugin_id);
    match h.runtime.metrics(id) {
        Ok(list) => to_c_string(json!({ "ok": true, "metrics": list })),
        Err(e) => err_json(e.to_string()),
    }
}

#[no_mangle]
pub unsafe extern "C" fn modiv_runtime_sha256_hex(data: *const u8, len: usize) -> *mut c_char {
    let bytes = if data.is_null() || len == 0 {
        &[][..]
    } else {
        slice::from_raw_parts(data, len)
    };
    let hex_str = sha256_hex(bytes);
    CString::new(hex_str)
        .unwrap_or_else(|_| CString::new("").expect("empty"))
        .into_raw()
}

#[no_mangle]
pub unsafe extern "C" fn modiv_runtime_json_patch_diff(
    old_json: *const c_char,
    new_json: *const c_char,
) -> *mut c_char {
    let Some(old_str) = cstr_to_str(old_json) else {
        return err_json("invalid old_json");
    };
    let Some(new_str) = cstr_to_str(new_json) else {
        return err_json("invalid new_json");
    };
    let old_val: Value = match serde_json::from_str(old_str) {
        Ok(v) => v,
        Err(e) => return err_json(format!("invalid old_json: {e}")),
    };
    let new_val: Value = match serde_json::from_str(new_str) {
        Ok(v) => v,
        Err(e) => return err_json(format!("invalid new_json: {e}")),
    };
    let patch = compute_json_patch(&old_val, &new_val);
    to_c_string(json!({ "ok": true, "patch": patch }))
}

#[no_mangle]
pub extern "C" fn modiv_runtime_ed25519_keypair() -> *mut c_char {
    let (public_key_hex, secret_key_hex) = ed25519_generate_keypair_hex();
    to_c_string(json!({
        "ok": true,
        "public_key_hex": public_key_hex,
        "secret_key_hex": secret_key_hex
    }))
}

#[no_mangle]
pub unsafe extern "C" fn modiv_runtime_ed25519_sign(
    secret_key_hex: *const c_char,
    data: *const u8,
    len: usize,
) -> *mut c_char {
    let Some(secret_str) = cstr_to_str(secret_key_hex) else {
        return err_json("invalid secret_key_hex");
    };
    let bytes = if data.is_null() || len == 0 {
        &[][..]
    } else {
        slice::from_raw_parts(data, len)
    };
    match ed25519_sign_hex(secret_str, bytes) {
        Ok(signature_hex) => to_c_string(json!({
            "ok": true,
            "signature_hex": signature_hex
        })),
        Err(e) => err_json(e.to_string()),
    }
}

#[no_mangle]
pub unsafe extern "C" fn modiv_runtime_ed25519_verify(
    public_key_hex: *const c_char,
    data: *const u8,
    len: usize,
    signature_hex: *const c_char,
) -> *mut c_char {
    let Some(pk_str) = cstr_to_str(public_key_hex) else {
        return err_json("invalid public_key_hex");
    };
    let Some(sig_str) = cstr_to_str(signature_hex) else {
        return err_json("invalid signature_hex");
    };
    let bytes = if data.is_null() || len == 0 {
        &[][..]
    } else {
        slice::from_raw_parts(data, len)
    };
    match ed25519_verify_hex(pk_str, bytes, sig_str) {
        Ok(valid) => to_c_string(json!({
            "ok": true,
            "valid": valid
        })),
        Err(e) => err_json(e.to_string()),
    }
}

#[no_mangle]
pub unsafe extern "C" fn modiv_runtime_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        let _ = CString::from_raw(ptr);
    }
}
