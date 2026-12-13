extends RefCounted

# 只缓存节点来源及顺序；所有碰撞属性和几何仍由调用方实时读取。
static var _trees: Dictionary = {}


static func get_sources(root: Node) -> Array:
	if not root.is_inside_tree():
		var sources: Array = root.find_children("*", "CollisionShape3D", true, false)
		sources.make_read_only()
		return sources
	var tree := root.get_tree()
	var tree_id := tree.get_instance_id()
	if not _trees.has(tree_id):
		var index := TreeIndex.new()
		index.tree = weakref(tree)
		index.on_empty = _remove_tree.bind(tree_id)
		_trees[tree_id] = index
		tree.tree_changed.connect(index.changed)
		tree.node_added.connect(index.on_added)
		tree.node_removed.connect(index.on_removed)
	var index: TreeIndex = _trees[tree_id]
	return index.sources(root)


static func _remove_tree(id: int) -> void:
	_trees.erase(id)


class TreeIndex extends RefCounted:
	var tree: WeakRef
	var on_empty: Callable
	var generation := 0
	var roots: Dictionary = {}
	var on_added := collision_membership_changed.bind(true)
	var on_removed := collision_membership_changed.bind(false)

	func changed() -> void:
		# 全树变化只要求复核顺序，不使来源成员列表失效。
		generation += 1

	func collision_membership_changed(node: Node, added: bool) -> void:
		if not node is CollisionShape3D:
			return
		for entry: Dictionary in roots.values():
			var root := entry.root.get_ref() as Node
			if is_instance_valid(root) and root.is_ancestor_of(node):
				# 同一节点在两次查询之间可能反复移出、挂回或换父级。
				var key := node.get_instance_id()
				entry.removed[key] = true
				if added:
					entry.added[key] = node
				else:
					entry.added.erase(key)

	func sources(root: Node) -> Array:
		var id := root.get_instance_id()
		if not roots.has(id):
			var exiting := remove_root.bind(id)
			roots[id] = {"root": weakref(root), "generation": -1, "added": {},
				"removed": {}, "nodes": [], "exiting": exiting}
			root.tree_exiting.connect(exiting)
		var entry: Dictionary = roots[id]
		if entry.generation < 0:
			var nodes: Array = root.find_children("*", "CollisionShape3D", true, false)
			nodes.make_read_only()
			entry.nodes = nodes
		elif not entry.removed.is_empty():
			# 避免一次生成或回收让整个楼层重新 find_children。只更新碰撞来源，
			# 保留调用方实时读取的碰撞层、启用状态、形状和全局变换。
			var nodes: Array = []
			var removed: Dictionary = entry.removed
			var reordered := false
			for node in entry.nodes:
				if not is_instance_valid(node) or removed.has(node.get_instance_id()):
					continue
				if not reordered and not nodes.is_empty() and not node.is_greater_than(nodes.back()):
					reordered = true
				nodes.append(node)
			var before := func(a: Node, b: Node) -> bool: return b.is_greater_than(a)
			if reordered:
				nodes.sort_custom(before)
			for node in entry.added.values():
				if is_instance_valid(node) and node.is_inside_tree() and root.is_ancestor_of(node):
					nodes.insert(nodes.bsearch_custom(node, before), node)
			entry.removed.clear()
			entry.added.clear()
			nodes.make_read_only()
			entry.nodes = nodes
		elif entry.generation != generation:
			# move_child 不触发节点进出树；只在树变过后线性复核一次，
			# 无关 UI/VFX 增删通常保持原顺序及同一数组，不再扫描全树。
			var nodes: Array = entry.nodes
			for position in range(1, nodes.size()):
				if not nodes[position].is_greater_than(nodes[position - 1]):
					var ordered := nodes.duplicate()
					ordered.sort_custom(func(a: Node, b: Node) -> bool: return b.is_greater_than(a))
					ordered.make_read_only()
					entry.nodes = ordered
					break
		entry.generation = generation
		return entry.nodes

	func remove_root(id: int) -> void:
		var entry: Dictionary = roots[id]
		var root := entry.root.get_ref() as Node
		if is_instance_valid(root) and root.tree_exiting.is_connected(entry.exiting):
			root.tree_exiting.disconnect(entry.exiting)
		roots.erase(id)
		if roots.is_empty():
			var source_tree := tree.get_ref() as SceneTree
			if is_instance_valid(source_tree):
				if source_tree.tree_changed.is_connected(changed):
					source_tree.tree_changed.disconnect(changed)
				source_tree.node_added.disconnect(on_added)
				source_tree.node_removed.disconnect(on_removed)
			on_empty.call()
