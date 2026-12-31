/* What Blood cannot say for the web, in C. link.sh compiles it and puts it in the library. */
typedef __SIZE_TYPE__ size_t;

/* Blood's own allocator takes all of the memory for itself, but here that is Godot's. link.sh
   leaves it out, and these are Godot's: malloc and so on are imported by their names. */
int posix_memalign(void **to, size_t align, size_t bytes);
void free(void *block);

__attribute__((visibility("hidden"))) void *blood_alloc(size_t bytes, size_t align) {
	void *block = 0;
	return posix_memalign(&block, align < 8 ? 8 : align, bytes) == 0 ? block : 0;
}
__attribute__((visibility("hidden"))) void blood_free(void *block, size_t bytes) {
	(void)bytes;
	free(block);
}

/* The addresses of the functions that Godot calls, in the order of Code in classes.blood. On the web,
   a function's address depends on its type, so all of them are written out here. */
typedef unsigned char Bool;
typedef void Level(size_t at, unsigned level);
typedef void Call(size_t at, size_t me, size_t args, long long count, size_t result, size_t error);
typedef void PtrCall(size_t at, size_t me, size_t args, size_t result);
typedef size_t New(size_t at, Bool notify);
typedef void Free(size_t at, size_t me);
typedef void Text(size_t me, size_t valid, size_t to);

extern Level xeno_start, xeno_finish;
extern Call xeno_method, xeno_get_state, xeno_set_state, xeno_get_derived;
extern PtrCall xeno_setter_ptr, xeno_run_ptr, xeno_get_state_ptr, xeno_set_state_ptr, xeno_get_derived_ptr;
extern New xeno_new_node, xeno_new_state, xeno_new_system;
extern Free xeno_free_object, xeno_free_cell;
extern Text xeno_state_text, xeno_derived_text;

size_t xeno_address(unsigned which) {
	void *const all[] = {
		xeno_start, xeno_finish, xeno_method, xeno_setter_ptr, xeno_run_ptr,
		xeno_get_state, xeno_get_state_ptr, xeno_set_state, xeno_set_state_ptr,
		xeno_get_derived, xeno_get_derived_ptr, xeno_new_node, xeno_new_state, xeno_new_system,
		xeno_free_object, xeno_free_cell, xeno_state_text, xeno_derived_text,
	};
	return (size_t)all[which];
}
