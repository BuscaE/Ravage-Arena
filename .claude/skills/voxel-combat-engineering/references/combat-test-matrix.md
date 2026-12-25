# Combat Test Matrix

| Case | Setup | Expected result |
|---|---|---|
| Active-window hit | Blade intersects during active phase | Candidate voxels evaluated |
| Startup contact | Blade intersects during startup | No damage |
| Recovery contact | Blade intersects during recovery | No damage |
| Fast crossing | Blade crosses thin target between frames | Swept test detects contact |
| Edge-on pass | Blade passes with narrow edge orientation | Result matches defined geometry |
| Self contact | Blade intersects attacker | Rejected unless explicitly designed |
| Duplicate samples | Several blade samples overlap same voxel | Voxel processed once per attack |
| Out of reach | Target outside configured reach | Rejected |
| Occluded target | Wall blocks blade | Result follows documented occlusion policy |
| Stale revision | Target changed since query | Revalidate or reject stale mutation |
| Concurrent attacks | Two valid attacks overlap | Ordered, conflict-safe mutations |
| Grid boundary | Contact exactly near voxel face | Stable deterministic result |
| Multi-component cut | Contact divides voxel structure | Structural system receives correct mutation |

Record exact attack ID, target ID, voxel revision, candidate voxel IDs, mutated voxel IDs, and elapsed query time for each automated test.
