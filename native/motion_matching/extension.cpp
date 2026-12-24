// Godot 4.6, interfaz C generada por el propio editor. No requiere godot-cpp.
#include "gdextension_interface.h"
#include "search.hpp"

namespace {
constexpr auto packed = GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY;
constexpr auto integer = GDEXTENSION_VARIANT_TYPE_INT;
GDExtensionInterfaceGetProcAddress get_proc;
GDExtensionClassLibraryPtr library;
GDExtensionInterfaceStringNameNewWithLatin1Chars new_name;
GDExtensionInterfaceVariantGetType type_of;
GDExtensionInterfacePackedFloat32ArrayOperatorIndexConst data;
GDExtensionVariantGetInternalPtrFunc get_array;
GDExtensionVariantGetInternalPtrFunc get_int;
GDExtensionVariantFromTypeConstructorFunc set_int;
GDExtensionPtrBuiltInMethod array_size;
GDExtensionPtrDestructor free_name;

template<class T>
T api(const char *name) { return reinterpret_cast<T>(get_proc(name)); }

struct Name {
    // StringName ocupa un puntero según extension_api.json.
    void *value;
    explicit Name(const char *name) { new_name(&value, name, false); }
    ~Name() { free_name(&value); }
};

int64_t length(const void *array) {
    int64_t result = 0;
    array_size(const_cast<void *>(array), nullptr, &result, 0);
    return result;
}

int64_t search(const void *database, const void *query, int64_t current) {
    const auto size = length(database);
    if (size <= 0 || size > 0x7fffffff || size % motion::width ||
        length(query) != motion::width || current < -1 || current >= size / motion::width)
        return -1;
    return motion::nearest(data(database, 0), int(size / motion::width),
                           data(query, 0), int(current));
}

void ptr_call(void *, void *, const void *const *args, void *out) {
    *static_cast<int64_t *>(out) = search(args[0], args[1], *static_cast<const int64_t *>(args[2]));
}

void call(void *, void *, const void *const *args, int64_t argc, void *out, GDExtensionCallError *err) {
    *err = {};
    if (argc != 3) {
        err->error = argc < 3 ? GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS : GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;
        err->expected = 3;
        return;
    }
    for (int i = 0; i < 3; ++i) {
        const auto expected = i == 2 ? integer : packed;
        if (type_of(args[i]) != expected) {
            *err = {GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT, i, expected};
            return;
        }
    }
    int64_t result = search(get_array(const_cast<void *>(args[0])), get_array(const_cast<void *>(args[1])),
                            *static_cast<int64_t *>(get_int(const_cast<void *>(args[2]))));
    set_int(out, &result);
}

void initialize(void *, GDExtensionInitializationLevel level) {
    if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
    Name cls("OniMotionSearch"), parent("Object"), method("nearest"), size("size");
    Name db("database"), q("query"), cur("current"), empty("");
    // Hash de PackedFloat32Array.size() en la API de Godot 4.6.
    array_size = api<GDExtensionInterfaceVariantGetPtrBuiltinMethod>("variant_get_ptr_builtin_method")(
        packed, &size.value, 3173160232);
    if (!array_size) return;
    GDExtensionClassCreationInfo5 cls_info{};
    cls_info.is_abstract = true;
    cls_info.is_exposed = true;
    api<GDExtensionInterfaceClassdbRegisterExtensionClass5>("classdb_register_extension_class5")(
        library, &cls.value, &parent.value, &cls_info);

    void *empty_string = nullptr;
    auto property = [&](GDExtensionVariantType type, Name &name) {
        return GDExtensionPropertyInfo{type, &name.value, &empty.value, 0, &empty_string, 6};
    };
    GDExtensionPropertyInfo args[] = {property(packed, db), property(packed, q), property(integer, cur)};
    auto ret = property(integer, empty);
    GDExtensionClassMethodArgumentMetadata metadata[3]{};
    GDExtensionClassMethodInfo info{};
    info.name = &method.value;
    info.call_func = call;
    info.ptrcall_func = ptr_call;
    info.method_flags = GDEXTENSION_METHOD_FLAG_NORMAL | GDEXTENSION_METHOD_FLAG_STATIC;
    info.has_return_value = true;
    info.return_value_info = &ret;
    info.argument_count = 3;
    info.arguments_info = args;
    info.arguments_metadata = metadata;
    api<GDExtensionInterfaceClassdbRegisterExtensionClassMethod>("classdb_register_extension_class_method")(
        library, &cls.value, &info);
}

void deinitialize(void *, GDExtensionInitializationLevel level) {
    if (level != GDEXTENSION_INITIALIZATION_SCENE || !array_size) return;
    Name cls("OniMotionSearch");
    api<GDExtensionInterfaceClassdbUnregisterExtensionClass>("classdb_unregister_extension_class")(library, &cls.value);
}
}

#ifdef _WIN32
#define ONI_EXPORT __declspec(dllexport)
#else
#define ONI_EXPORT __attribute__((visibility("default")))
#endif

extern "C" ONI_EXPORT GDExtensionBool oni_motion_init(GDExtensionInterfaceGetProcAddress get,
        GDExtensionClassLibraryPtr lib, GDExtensionInitialization *init) {
    get_proc = get;
    library = lib;
    new_name = api<GDExtensionInterfaceStringNameNewWithLatin1Chars>("string_name_new_with_latin1_chars");
    free_name = api<GDExtensionInterfaceVariantGetPtrDestructor>("variant_get_ptr_destructor")(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    type_of = api<GDExtensionInterfaceVariantGetType>("variant_get_type");
    data = api<GDExtensionInterfacePackedFloat32ArrayOperatorIndexConst>("packed_float32_array_operator_index_const");
    auto getter = api<GDExtensionInterfaceGetVariantGetInternalPtrFunc>("variant_get_ptr_internal_getter");
    get_array = getter(packed);
    get_int = getter(integer);
    set_int = api<GDExtensionInterfaceGetVariantFromTypeConstructor>("get_variant_from_type_constructor")(integer);
    init->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
    init->initialize = initialize;
    init->deinitialize = deinitialize;
    init->userdata = nullptr;
    return new_name && free_name && type_of && data && get_array && get_int && set_int;
}
