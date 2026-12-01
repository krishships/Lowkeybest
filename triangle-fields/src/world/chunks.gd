extends RefCounted
class_name ChunkStreamer

## Distance culling in chunks: only props inside the streaming radius exist as
## instances. Keeps a bigger world affordable without touching the generator.

var chunk_size := 64.0
var radius := 190.0

func chunk_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / chunk_size), floori(pos.z / chunk_size))

func visible_chunks(player_pos: Vector3) -> Array:
	var out: Array = []
	var c := chunk_of(player_pos)
	var r := int(ceil(radius / chunk_size))
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var centre := Vector3((c.x + dx + 0.5) * chunk_size, 0.0, (c.y + dz + 0.5) * chunk_size)
			if Vector2(centre.x - player_pos.x, centre.z - player_pos.z).length() <= radius + chunk_size:
				out.append(Vector2i(c.x + dx, c.y + dz))
	return out

func filter(props: Array, player_pos: Vector3) -> Array:
	var keep: Array = []
	for p in props:
		var pos: Vector3 = p["pos"]
		if Vector2(pos.x - player_pos.x, pos.z - player_pos.z).length() <= radius:
			keep.append(p)
	return keep
