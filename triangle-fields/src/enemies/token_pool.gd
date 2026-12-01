extends RefCounted
class_name TokenPool

## Combat tokens: only N enemies may attack at once. Everyone else circles.
## Prevents the "five baddies swing in the same millisecond" problem.

var max_tokens := 2
var _holders := {}

func request(id: int) -> bool:
	if _holders.has(id):
		return true
	if _holders.size() >= max_tokens:
		return false
	_holders[id] = true
	return true

func release(id: int) -> void:
	_holders.erase(id)

func release_all() -> void:
	_holders.clear()

func active() -> int:
	return _holders.size()

func holds(id: int) -> bool:
	return _holders.has(id)
