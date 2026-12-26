#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

class DriveCore : public RefCounted {
    GDCLASS(DriveCore, RefCounted)
protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("mph", "metres_per_second"), &DriveCore::mph);
    }
public:
    double mph(double metres_per_second) const { return metres_per_second * 3600.0 / 1609.344; }
};

static void initialize(ModuleInitializationLevel level) {
    if (level == MODULE_INITIALIZATION_LEVEL_SCENE) GDREGISTER_CLASS(DriveCore);
}
static void uninitialize(ModuleInitializationLevel) {}

extern "C" GDExtensionBool GDE_EXPORT drive_init(
        GDExtensionInterfaceGetProcAddress get_proc,
        GDExtensionClassLibraryPtr library,
        GDExtensionInitialization* initialization) {
    GDExtensionBinding::InitObject init(get_proc,library,initialization);
    init.register_initializer(initialize);
    init.register_terminator(uninitialize);
    init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
    return init.init();
}
