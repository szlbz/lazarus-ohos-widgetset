/*
 * napi_init.cpp - OpenHarmony XComponent <-> LCL bridge.
 *
 * Loaded by the ArkTS XComponent's libraryname="lclbridge".
 * In Init() we resolve OH_NativeXComponent from the NAPI exports object
 * (OH_NATIVE_XCOMPONENT_OBJ) and register lifecycle/touch callbacks.
 * Callbacks only forward data to the Pascal liblclapp.so C ABI:
 *
 *   OHOS_LCL_Start(window, width, height)
 *   OHOS_LCL_Resize(width, height)
 *   OHOS_LCL_Pointer(action, id, x, y)
 *   OHOS_LCL_Stop()
 */
#include <cstdint>
#include <cstdint>
#include <string>
#include <napi/native_api.h>
#if __has_include("ace/xcomponent/native_interface_xcomponent.h")
#include "ace/xcomponent/native_interface_xcomponent.h"
#elif __has_include("arkui/native_interface_xcomponent.h")
#include "arkui/native_interface_xcomponent.h"
#else
#include "arkui/native_xcomponent.h"
#endif
#include "hilog/log.h"

#undef LOG_DOMAIN
#undef LOG_TAG
#define LOG_DOMAIN 0x3200
#define LOG_TAG "LclBridge"
#define LOGI(...) OH_LOG_Print(LOG_APP, LOG_INFO, LOG_DOMAIN, LOG_TAG, __VA_ARGS__)
#define LOGE(...) OH_LOG_Print(LOG_APP, LOG_ERROR, LOG_DOMAIN, LOG_TAG, __VA_ARGS__)

extern "C" {
    int OHOS_LCL_Start(void* window, int width, int height);
    int OHOS_LCL_Resize(int width, int height);
    int OHOS_LCL_Pointer(int action, int id, float x, float y);
    int OHOS_LCL_Stop(void);
    int OHOS_LCL_SetFilesDir(const char* dir);
    int OHOS_LCL_SetKeyboardHook(void* proc);
    int OHOS_LCL_SetSaveHook(void* proc);
    int OHOS_LCL_SetDensity(double density);
    int OHOS_LCL_Text(const char* utf8, int len);
    int OHOS_LCL_SetText(const char* utf8, int len);
    int OHOS_LCL_SetSel(int selStart, int selEnd);
    int OHOS_LCL_ClipOp(int op);
    int OHOS_LCL_Key(int key);
    int OHOS_LCL_InputDone(void);
}

namespace {

OH_NativeXComponent* gComponent = nullptr;
uint64_t gWidth = 0;
uint64_t gHeight = 0;

enum LclPointerAction {
    LCL_POINTER_DOWN = 0,
    LCL_POINTER_MOVE = 1,
    LCL_POINTER_UP = 2,
    LCL_POINTER_CANCEL = 3,
};

// Defined below; registered into Pascal so LCL edit controls can raise the
// soft keyboard overlay.
void InputSetVisible(int want, int x, int y, int w, int h, int font, int multi,
                     const char* text);
void SaveRequested(const char* name);

void OnSurfaceCreatedCB(OH_NativeXComponent* component, void* window)
{
    LOGI("OnSurfaceCreated");
    OH_NativeXComponent_GetXComponentSize(component, window, &gWidth, &gHeight);
    LOGI("surface size: %{public}llu x %{public}llu",
         (unsigned long long)gWidth, (unsigned long long)gHeight);
    OHOS_LCL_SetKeyboardHook(reinterpret_cast<void*>(&InputSetVisible));
    OHOS_LCL_SetSaveHook(reinterpret_cast<void*>(&SaveRequested));
    int rc = OHOS_LCL_Start(window, static_cast<int>(gWidth), static_cast<int>(gHeight));
    LOGI("OHOS_LCL_Start rc=%{public}d", rc);
}

void OnSurfaceChangedCB(OH_NativeXComponent* component, void* window)
{
    uint64_t w = 0, h = 0;
    OH_NativeXComponent_GetXComponentSize(component, window, &w, &h);
    if (w == gWidth && h == gHeight) {
        return;
    }
    gWidth = w;
    gHeight = h;
    LOGI("OnSurfaceChanged: %{public}llu x %{public}llu",
         (unsigned long long)w, (unsigned long long)h);
    OHOS_LCL_Resize(static_cast<int>(w), static_cast<int>(h));
}

void OnSurfaceDestroyedCB(OH_NativeXComponent* component, void* window)
{
    LOGI("OnSurfaceDestroyed");
    OHOS_LCL_Stop();
}

void DispatchTouchEventCB(OH_NativeXComponent* component, void* window)
{
    OH_NativeXComponent_TouchEvent event;
    if (OH_NativeXComponent_GetTouchEvent(component, window, &event) !=
        OH_NATIVEXCOMPONENT_RESULT_SUCCESS) {
        return;
    }
    int action;
    switch (event.type) {
        case OH_NATIVEXCOMPONENT_DOWN:
            action = LCL_POINTER_DOWN;
            break;
        case OH_NATIVEXCOMPONENT_MOVE:
            action = LCL_POINTER_MOVE;
            break;
        case OH_NATIVEXCOMPONENT_UP:
            action = LCL_POINTER_UP;
            break;
        case OH_NATIVEXCOMPONENT_CANCEL:
            action = LCL_POINTER_CANCEL;
            break;
        default:
            return;
    }
    OHOS_LCL_Pointer(action, static_cast<int>(event.id), event.x, event.y);
}

OH_NativeXComponent_Callback gXComponentCallback = {};

void InitXComponentCallback()
{
    gXComponentCallback.OnSurfaceCreated    = OnSurfaceCreatedCB;
    gXComponentCallback.OnSurfaceChanged    = OnSurfaceChangedCB;
    gXComponentCallback.OnSurfaceDestroyed  = OnSurfaceDestroyedCB;
    gXComponentCallback.DispatchTouchEvent  = DispatchTouchEventCB;
}

napi_value Probe(napi_env env, napi_callback_info info)
{
    LOGI("Probe called from ArkTS");
    napi_value result;
    napi_create_string_utf8(env, "lclbridge-loaded", NAPI_AUTO_LENGTH, &result);
    return result;
}

// ---------------------------------------------------------------------------
// Soft keyboard bridge.
//
// The LCL controls are painted by CustomDrawn into the XComponent surface, so
// there is no ArkUI text field for the IME to attach to, and the C input-method
// API (OH_InputMethodController_Attach) returns IME_ERR_NULL_POINTER here
// because it needs a UIContext we cannot obtain from a plain NAPI module.
//
// So the ArkTS page hosts a TextInput overlay instead: Pascal asks for it via
// the hook registered by OHOS_LCL_SetKeyboardHook(), ArkTS positions it exactly
// over the focused LCL edit control and the platform IME does the typing.  Each
// edit is mirrored back into the LCL control through OHOS_LCL_SetText().
// ---------------------------------------------------------------------------
struct InputRequest {
    int want;
    int x;
    int y;
    int w;
    int h;
    int font;
    int multi;
    std::string text;
};

napi_threadsafe_function gInputSink = nullptr;

void InputSinkCall(napi_env env, napi_value jsCb, void* /*ctx*/, void* data)
{
    InputRequest* req = static_cast<InputRequest*>(data);
    if (req == nullptr) {
        return;
    }
    if (env != nullptr && jsCb != nullptr) {
        napi_value argv[8];
        napi_value undef = nullptr;
        napi_get_undefined(env, &undef);
        napi_create_int32(env, req->want, &argv[0]);
        napi_create_int32(env, req->x, &argv[1]);
        napi_create_int32(env, req->y, &argv[2]);
        napi_create_int32(env, req->w, &argv[3]);
        napi_create_int32(env, req->h, &argv[4]);
        napi_create_int32(env, req->font, &argv[5]);
        napi_create_int32(env, req->multi, &argv[6]);
        napi_create_string_utf8(env, req->text.c_str(), req->text.size(), &argv[7]);
        napi_call_function(env, undef, jsCb, 8, argv, nullptr);
    }
    delete req;
}

// Called from the Pascal (LCL) thread.
void InputSetVisible(int want, int x, int y, int w, int h, int font, int multi,
                     const char* text)
{
    if (gInputSink == nullptr) {
        LOGI("input sink not ready (want=%{public}d)", want);
        return;
    }
    InputRequest* req = new InputRequest();
    req->want = want;
    req->x = x;
    req->y = y;
    req->w = w;
    req->h = h;
    req->font = font;
    req->multi = multi;
    req->text = text != nullptr ? text : "";
    napi_call_threadsafe_function(gInputSink, req, napi_tsfn_nonblocking);
}

// ---------------------------------------------------------------------------
// PDF/OFD 导出完成后，Pascal 只把沙箱里的文件名交过来；ArkTS 负责弹
// DocumentViewPicker 让用户选“文档”目录并把副本写过去。走线程安全函数
// 是因为通知来自 LCL 的 UI 线程，而 picker 必须在 ArkTS 主线程调用。
// ---------------------------------------------------------------------------
struct SaveRequest {
    std::string name;
};

napi_threadsafe_function gSaveSink = nullptr;

void SaveSinkCall(napi_env env, napi_value jsCb, void* /*ctx*/, void* data)
{
    SaveRequest* req = static_cast<SaveRequest*>(data);
    if (req == nullptr) {
        return;
    }
    if (env != nullptr && jsCb != nullptr) {
        napi_value argv[1];
        napi_value undef = nullptr;
        napi_get_undefined(env, &undef);
        napi_create_string_utf8(env, req->name.c_str(), req->name.size(), &argv[0]);
        napi_call_function(env, undef, jsCb, 1, argv, nullptr);
    }
    delete req;
}

void SaveRequested(const char* name)
{
    if (gSaveSink == nullptr) {
        LOGI("save sink not ready (name=%{public}s)", name != nullptr ? name : "");
        return;
    }
    SaveRequest* req = new SaveRequest();
    req->name = name != nullptr ? name : "";
    napi_call_threadsafe_function(gSaveSink, req, napi_tsfn_nonblocking);
}

napi_value SetSaveSink(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value argv[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    if (argc < 1) {
        return nullptr;
    }
    napi_valuetype t = napi_undefined;
    napi_typeof(env, argv[0], &t);
    if (t != napi_function) {
        LOGE("setSaveSink expects a function");
        return nullptr;
    }
    if (gSaveSink != nullptr) {
        napi_release_threadsafe_function(gSaveSink, napi_tsfn_release);
        gSaveSink = nullptr;
    }
    napi_value name;
    napi_create_string_utf8(env, "lclSaveSink", NAPI_AUTO_LENGTH, &name);
    napi_status st = napi_create_threadsafe_function(
        env, argv[0], nullptr, name, 4, 1, nullptr, nullptr, nullptr,
        SaveSinkCall, &gSaveSink);
    LOGI("setSaveSink status=%{public}d", static_cast<int>(st));
    return nullptr;
}

napi_value SetDensity(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value argv[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    double density = 0.0;
    if (argc >= 1) {
        napi_get_value_double(env, argv[0], &density);
    }
    int applied = OHOS_LCL_SetDensity(density);
    LOGI("density=%{public}f applied=%{public}d", density, applied);
    return nullptr;
}

napi_value SetInputSink(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value argv[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    if (argc < 1) {
        return nullptr;
    }
    napi_valuetype t = napi_undefined;
    napi_typeof(env, argv[0], &t);
    if (t != napi_function) {
        LOGE("setInputSink expects a function");
        return nullptr;
    }
    if (gInputSink != nullptr) {
        napi_release_threadsafe_function(gInputSink, napi_tsfn_release);
        gInputSink = nullptr;
    }
    napi_value name;
    napi_create_string_utf8(env, "lclInputSink", NAPI_AUTO_LENGTH, &name);
    napi_status st = napi_create_threadsafe_function(
        env, argv[0], nullptr, name, 8, 1, nullptr, nullptr, nullptr,
        InputSinkCall, &gInputSink);
    LOGI("setInputSink status=%{public}d", static_cast<int>(st));
    return nullptr;
}

napi_value SetFieldText(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value argv[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    char buf[4096] = {0};
    size_t len = 0;
    if (argc >= 1) {
        napi_get_value_string_utf8(env, argv[0], buf, sizeof(buf), &len);
    }
    OHOS_LCL_SetText(buf, static_cast<int>(len));
    return nullptr;
}

// Copy / cut / paste / select-all for the focused text control.  Done on the
// Pascal side: the text belongs to LCL, and its SelText handles UTF-8 by
// character, so multi-byte text never gets sliced in half.
napi_value ClipOp(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value argv[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    int32_t op = 0;
    if (argc >= 1) {
        napi_get_value_int32(env, argv[0], &op);
    }
    OHOS_LCL_ClipOp(static_cast<int>(op));
    return nullptr;
}

napi_value SendKey(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value argv[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    int32_t code = 0;
    if (argc >= 1) {
        napi_get_value_int32(env, argv[0], &code);
    }
    OHOS_LCL_Key(code);
    return nullptr;
}

napi_value InputDone(napi_env env, napi_callback_info info)
{
    OHOS_LCL_InputDone();
    return nullptr;
}

// Caret / selection of the invisible overlay, forwarded on every
// onTextSelectionChange.  Without it the LCL control only ever knew that the
// text changed, so the caret always stayed at the end of the string: arrow
// keys, Home/End and taps inside the text did nothing visible.
napi_value SetFieldSelection(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value argv[2] = {nullptr, nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    int32_t selStart = -1;
    int32_t selEnd = -1;
    if (argc >= 2) {
        napi_get_value_int32(env, argv[0], &selStart);
        napi_get_value_int32(env, argv[1], &selEnd);
    }
    OHOS_LCL_SetSel(selStart, selEnd);
    return nullptr;
}

napi_value SetFilesDir(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value argv[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    char dir[1024] = {0};
    if (argc >= 1) {
        size_t len = 0;
        napi_get_value_string_utf8(env, argv[0], dir, sizeof(dir), &len);
    }
    OHOS_LCL_SetFilesDir(dir);
    LOGI("filesDir=%{public}s", dir);
    return nullptr;
}

napi_value Init(napi_env env, napi_value exports)
{
    LOGI("Init begins");

    // Always export a probe function so ArkTS can confirm this module loaded.
    napi_value probeFn;
    if (napi_create_function(env, "probe", NAPI_AUTO_LENGTH, Probe, nullptr,
                             &probeFn) == napi_ok) {
        napi_set_named_property(env, exports, "probe", probeFn);
    }

    napi_value sinkFn;
    if (napi_create_function(env, "setInputSink", NAPI_AUTO_LENGTH, SetInputSink,
                             nullptr, &sinkFn) == napi_ok) {
        napi_set_named_property(env, exports, "setInputSink", sinkFn);
    }

    napi_value saveSinkFn;
    if (napi_create_function(env, "setSaveSink", NAPI_AUTO_LENGTH, SetSaveSink,
                             nullptr, &saveSinkFn) == napi_ok) {
        napi_set_named_property(env, exports, "setSaveSink", saveSinkFn);
    }

    napi_value fieldTextFn;
    if (napi_create_function(env, "setFieldText", NAPI_AUTO_LENGTH, SetFieldText,
                             nullptr, &fieldTextFn) == napi_ok) {
        napi_set_named_property(env, exports, "setFieldText", fieldTextFn);
    }

    napi_value inputDoneFn;
    if (napi_create_function(env, "inputDone", NAPI_AUTO_LENGTH, InputDone,
                             nullptr, &inputDoneFn) == napi_ok) {
        napi_set_named_property(env, exports, "inputDone", inputDoneFn);
    }

    napi_value sendKeyFn;
    if (napi_create_function(env, "sendKey", NAPI_AUTO_LENGTH, SendKey,
                             nullptr, &sendKeyFn) == napi_ok) {
        napi_set_named_property(env, exports, "sendKey", sendKeyFn);
    }

    napi_value fieldSelFn;
    if (napi_create_function(env, "setFieldSelection", NAPI_AUTO_LENGTH,
                             SetFieldSelection, nullptr, &fieldSelFn) == napi_ok) {
        napi_set_named_property(env, exports, "setFieldSelection", fieldSelFn);
    }

    napi_value clipOpFn;
    if (napi_create_function(env, "clipOp", NAPI_AUTO_LENGTH, ClipOp, nullptr,
                             &clipOpFn) == napi_ok) {
        napi_set_named_property(env, exports, "clipOp", clipOpFn);
    }

    napi_value densityFn;
    if (napi_create_function(env, "setDensity", NAPI_AUTO_LENGTH, SetDensity,
                             nullptr, &densityFn) == napi_ok) {
        napi_set_named_property(env, exports, "setDensity", densityFn);
    }

    napi_value filesDirFn;
    if (napi_create_function(env, "setFilesDir", NAPI_AUTO_LENGTH, SetFilesDir,
                             nullptr, &filesDirFn) == napi_ok) {
        napi_set_named_property(env, exports, "setFilesDir", filesDirFn);
    }

    napi_value exportInstance = nullptr;
    if (napi_get_named_property(env, exports, OH_NATIVE_XCOMPONENT_OBJ,
                                &exportInstance) != napi_ok) {
        LOGE("napi_get_named_property(OH_NATIVE_XCOMPONENT_OBJ) failed");
        return exports;
    }
    if (napi_unwrap(env, exportInstance,
                    reinterpret_cast<void**>(&gComponent)) != napi_ok ||
        gComponent == nullptr) {
        LOGE("napi_unwrap(NativeXComponent) failed");
        return exports;
    }

    char id[OH_XCOMPONENT_ID_LEN_MAX + 1] = {};
    uint64_t idSize = OH_XCOMPONENT_ID_LEN_MAX + 1;
    OH_NativeXComponent_GetXComponentId(gComponent, id, &idSize);
    LOGI("XComponent id: %{public}s", id);

    InitXComponentCallback();
    int32_t ret = OH_NativeXComponent_RegisterCallback(gComponent,
                                                        &gXComponentCallback);
    LOGI("RegisterCallback ret=%{public}d", ret);
    return exports;
}

napi_module gModule = {};

void InitNapiModule()
{
    gModule.nm_version = 1;
    gModule.nm_flags = 0;
    gModule.nm_filename = nullptr;
    gModule.nm_register_func = Init;
    gModule.nm_modname = const_cast<char*>("lclbridge");
    gModule.nm_priv = nullptr;
}

}  // namespace

extern "C" __attribute__((constructor)) void RegisterLclBridgeModule(void)
{
    OH_LOG_Print(LOG_APP, LOG_INFO, LOG_DOMAIN, LOG_TAG,
                 "constructor: registering lclbridge NAPI module");
    InitNapiModule();
    napi_module_register(&gModule);
    OH_LOG_Print(LOG_APP, LOG_INFO, LOG_DOMAIN, LOG_TAG,
                 "constructor: napi_module_register done");
}
