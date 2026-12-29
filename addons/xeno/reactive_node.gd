class_name ReactiveNode
extends RefCounted
## A vertex of the reactive graph: a ref, computed, effect or scope.
##
## Port of alien-signals' [code]ReactiveNode[/code]. [member deps] and
## [member subs] are the heads of two intrusive doubly linked lists of
## [ReactiveLink]; the graph never allocates arrays or dictionaries.

enum Flags {
	NONE = 0,
	## Holds a value that others can depend on.
	MUTABLE = 1,
	## Is an effect that wants to be notified.
	WATCHING = 2,
	## Is currently collecting dependencies.
	RECURSED_CHECK = 4,
	## Was invalidated by its own run.
	RECURSED = 8,
	## Is known to be stale.
	DIRTY = 16,
	## May be stale: something upstream changed.
	PENDING = 32,
}

var flags: int = Flags.NONE
var deps: ReactiveLink
var deps_tail: ReactiveLink
var subs: ReactiveLink
var subs_tail: ReactiveLink
