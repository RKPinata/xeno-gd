class_name ReactiveLink
extends RefCounted
## An edge of the reactive graph: [member sub] depends on [member dep].
##
## Port of alien-signals' [code]Link[/code]. Every link sits in two lists at
## once: its subscriber's dependencies and its dependency's subscribers.

## [member version] of a link that is no longer part of the graph.
const REMOVED: int = -1

var version: int
var dep: ReactiveNode
var sub: ReactiveNode
var prev_sub: ReactiveLink
var next_sub: ReactiveLink
var prev_dep: ReactiveLink
var next_dep: ReactiveLink
