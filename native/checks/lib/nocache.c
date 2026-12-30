/* Loaded with LD_PRELOAD for valgrind. Blood keeps freed blocks for itself, which hides mistakes from
   valgrind, and ignores BLOOD_RT_NOCACHE=1 in a process that has threads already, as Godot has. It does
   stop doing that when it finds AddressSanitizer, which it knows by this name. */
void __asan_init(void) {}
