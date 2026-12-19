# Grass court graphics pass

The starting build uses Swift with an SCNView backed by SceneKit on Apple silicon. All players, bystanders and equipment are assembled from separate Swift geometry nodes. The 60 Hz reference samples drive object transforms while tennis physics ticks at 240 Hz. There is no imported skeleton or mesh deformation. This makes elbows, shoulders and clothing read as separate rigid pieces. The existing match is preserved in a local backup with a before frame.

1. Reframe from further back, use directional summer light, and create a worn striped grass surface with white painted lines. Preserve gameplay and original venue branding.
2. Build and skin an anatomical athlete in Blender. Check the face, hands, footwear, garment edges, full body, game camera and action poses in the native renderer.
3. Review the player before investing in additional figures and stadium details according to the player's preference. Validate the match and controls again.
