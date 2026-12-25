# Roblox Combat Integration Notes

- Use Roblox input APIs on the client for responsive controls, but keep attack eligibility and damage authoritative on the server.
- RemoteEvents are message transport, not a security boundary.
- Validate numeric inputs for type, finiteness, and reasonable bounds.
- Apply rate limits and sequence/replay checks.
- Do not let a client choose arbitrary target voxel IDs or damage amounts.
- Roblox raycasts and shape casts can help with world obstruction and broad-phase queries, but a simplified proxy hit is not equivalent to exact voxel intersection.
- Keep authoritative simulation timestamps and target revisions explicit.
- Avoid creating a physical Part for every transient hit-query sample.
- Profile in a multi-client Studio test, not only in solo play.
- Recheck current Creator Hub documentation when relying on specific engine API limits or behavior.
