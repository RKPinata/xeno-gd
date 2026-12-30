//! Spike: only state, sync and batch, to measure what a native core could gain.
use godot::prelude::*;
use godot::init::InitStage;
use std::cell::RefCell;

struct Ext;
#[gdextension]
unsafe impl ExtensionLibrary for Ext {
    // Callables must go before the engine does.
    fn on_stage_deinit(stage: InitStage) { if stage == InitStage::Scene { drop(RT.take()) } }
}

#[derive(Default)]
struct StateNode { subs: Vec<usize> }
struct ListenerNode { fun: Callable, deps: Vec<usize>, cursor: usize, queued: bool, active: bool }
#[derive(Default)]
struct Rt { states: Vec<StateNode>, listeners: Vec<ListenerNode>, active: Option<usize>, queue: Vec<usize>, head: usize, batch: u32, flushing: bool }

thread_local!(static RT: RefCell<Rt> = RefCell::new(Rt::default()));

impl Rt {
    fn track(&mut self, state: usize) {
        let Some(l) = self.active else { return };
        let node = &mut self.listeners[l];
        // Same order as last time: nothing to do but move on.
        if node.deps.get(node.cursor) == Some(&state) { node.cursor += 1; return }
        if node.deps[..node.cursor].contains(&state) { return }
        let known = node.deps[node.cursor..].iter().position(|d| *d == state);
        match known {
            Some(at) => node.deps.swap(node.cursor, node.cursor + at),
            None => { let c = node.cursor; node.deps.insert(c, state); self.states[state].subs.push(l) }
        }
        self.listeners[l].cursor += 1;
    }
    fn untrack_rest(&mut self, l: usize) {
        let from = self.listeners[l].cursor;
        if from == self.listeners[l].deps.len() { return }
        for d in self.listeners[l].deps.split_off(from) { self.states[d].subs.retain(|s| *s != l) }
    }
}

fn run(l: usize) {
    let (fun, prev) = RT.with_borrow_mut(|rt| {
        let node = &mut rt.listeners[l];
        node.queued = false;
        if !node.active { return (None, None) }
        node.cursor = 0;
        (Some(node.fun.clone()), rt.active.replace(l))
    });
    let Some(fun) = fun else { return };
    fun.call(&[]);  // No borrow is held: this runs user code.
    RT.with_borrow_mut(|rt| { rt.active = prev; rt.untrack_rest(l) });
}

fn flush() {
    if RT.with_borrow_mut(|rt| std::mem::replace(&mut rt.flushing, true)) { return }
    loop {
        let next = RT.with_borrow_mut(|rt| { let n = rt.queue.get(rt.head).copied(); rt.head += 1; n });
        match next { Some(l) => run(l), None => break }
    }
    RT.with_borrow_mut(|rt| { rt.queue.clear(); rt.head = 0; rt.flushing = false });
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
struct NativeState { #[var(get = get_value, set = set_value)] value: Variant, id: usize, base: Base<RefCounted> }
#[godot_api]
impl NativeState {
    #[func] fn get_value(&self) -> Variant { RT.with_borrow_mut(|rt| rt.track(self.id)); self.value.clone() }
    #[func] fn set_value(&mut self, value: Variant) {
        if godot::global::is_same(&self.value, &value) { return }
        self.value = value;
        let id = self.id;
        let now = RT.with_borrow_mut(|rt| {
            for i in 0..rt.states[id].subs.len() {
                let l = rt.states[id].subs[i];
                if rt.active != Some(l) && !std::mem::replace(&mut rt.listeners[l].queued, true) { rt.queue.push(l) }
            }
            rt.batch == 0
        });
        if now {
            let _others_may_read = self.base_mut();
            flush()
        }
    }
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
struct NativeListener { id: usize }
#[godot_api]
impl NativeListener {
    #[func] fn stop(&self) { RT.with_borrow_mut(|rt| { rt.listeners[self.id].active = false; rt.listeners[self.id].cursor = 0; rt.untrack_rest(self.id) }) }
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
struct NX {}
#[godot_api]
impl NX {
    /// Lets go of every listener while scripts still exist.
    #[func] fn reset() {
        // Freed after the borrow: this can run user code. States stay usable.
        let _gone: Vec<Callable> = RT.with_borrow_mut(|rt| {
            for s in &mut rt.states { s.subs.clear() }
            rt.listeners.iter_mut().map(|l| {
                l.active = false; l.deps.clear(); l.cursor = 0;
                std::mem::replace(&mut l.fun, Callable::invalid())
            }).collect()
        });
    }
    #[func] fn state(value: Variant) -> Gd<NativeState> {
        let id = RT.with_borrow_mut(|rt| { rt.states.push(StateNode::default()); rt.states.len() - 1 });
        Gd::from_init_fn(|base| NativeState { value, id, base })
    }
    #[func] fn sync(fun: Callable) -> Gd<NativeListener> {
        let id = RT.with_borrow_mut(|rt| { rt.listeners.push(ListenerNode { fun, deps: vec![], cursor: 0, queued: false, active: true }); rt.listeners.len() - 1 });
        run(id);
        Gd::from_object(NativeListener { id })
    }
    #[func] fn batch(fun: Callable) {
        RT.with_borrow_mut(|rt| rt.batch += 1);
        fun.call(&[]);
        if RT.with_borrow_mut(|rt| { rt.batch -= 1; rt.batch == 0 }) { flush() }
    }
}
