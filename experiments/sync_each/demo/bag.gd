extends VBoxContainer

const ItemRow := preload("item_row.tscn")

var items := X.state([])

func _ready():
	X.sync_each(items, $Rows, func(item):
		var row := ItemRow.instantiate()
		row.item = item
		return row)
