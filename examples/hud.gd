extends Control
## Shows the state. Every line below is one thing on screen and what it follows.

const State := preload("state.gd")
const GraphView := preload("graph_view.gd")


func setup(state: State, graph: GraphView) -> void:
	graph.track("$Score", X.effect(func(): %Score.text = str(state.score.value)))
	graph.track("$Wave", X.effect(func(): %Wave.text = "Wave %d" % state.wave.value))
	graph.track("$Ammo", X.effect(func(): %Ammo.loaded = state.ammo.value))
	graph.track("$Reload", X.effect(func(): %Reload.text = "Reload" if state.is_empty.value else "Reload (R)"))

	# While the box is not ticked, this effect does not depend on accuracy at all:
	# the edge disappears from the graph, and accuracy is not computed.
	graph.track("$Accuracy", X.effect(func():
		%Accuracy.text = "%d%% hit" % state.accuracy.value if state.show_accuracy.value else ""))

	%ShowAccuracy.toggled.connect(func(on): state.show_accuracy.value = on)
	%Reload.pressed.connect(state.reload)
