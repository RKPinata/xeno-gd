class_name ReactivityTest
extends GutTest
## Base for the tests that are ported from JavaScript, see tools/fuzz/README.md.
##
## Like upstream's conformance adapter, every test runs inside an effect scope
## that is stopped afterwards. Nothing a test creates may outlive that.
##
## Porting conventions, because GDScript lambdas capture locals by value and the
## language has no exceptions:
## [codeblock]
## let calls = 0; ... calls++          var n: Dictionary = {calls = 0}; ... n.calls += 1
## throw new Error("x")                assert(raise("x"))
## try { f() } catch {}                attempt(f)
## expect(f).toThrow("x")              assert_raises(f, "x")
## [/codeblock]
## A failed [code]assert[/code] aborts only the callback it is in, which then
## returns its type's default value. The caller carries on.

var raised: Array[String] = []
var _scope: ReactiveEffectScope


func before_each() -> void:
	raised.clear()
	_scope = X.effect_scope()
	X.set_active_sub(_scope)


func after_each() -> void:
	assert_same(X.get_active_sub(), _scope, "The active subscriber is restored")
	assert_eq(X.get_batch_depth(), 0, "Every batch is closed")
	X.set_active_sub(null)
	_scope.stop()
	assert_null(_scope.deps, "The scope lets go of everything")
	_scope = null


## Always false, so that [code]assert(raise("message"))[/code] is a throw.
func raise(message: String) -> bool:
	raised.append(message)
	return false


## Calls [param fn], allowing errors.
func attempt(fn: Callable) -> void:
	Engine.print_error_messages = false
	fn.call()
	Engine.print_error_messages = true


func assert_raises(fn: Callable, message: String) -> void:
	raised.clear()
	attempt(fn)
	assert_has(raised, message, "Should raise '%s'" % message)
