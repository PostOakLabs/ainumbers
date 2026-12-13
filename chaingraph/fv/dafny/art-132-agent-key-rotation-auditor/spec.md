# Proven properties

1. The key age is known exactly when both the creation and current timestamps are present.
2. When the key age is known, it equals the current timestamp minus the creation timestamp.
3. Rotation is due exactly when both timestamps are present and the key age is at least the maximum age.
4. The posture is healthy exactly when rotation is not due and the algorithm is ed25519.
5. The posture is rotation staged exactly when rotation is due and a successor key is present.
6. The posture is action required exactly when rotation is not due with a bad algorithm or rotation is due without a successor key.
7. The algorithm flag echoes whether the algorithm is ed25519.
8. The successor key flag echoes whether a successor key is present.
9. When the key age is unknown, rotation is not due.
10. When the key age is unknown, the posture is healthy exactly when the algorithm is ed25519.
11. When the key age is unknown, the posture is action required exactly when the algorithm is not ed25519.
12. A due key with a valid algorithm and a successor key has rotation staged posture.
13. With both timestamps present, a non-positive maximum age and a current timestamp at or after creation, rotation is due.
14. Rotation due is monotone in the current timestamp: if an earlier timestamp makes rotation due, every later timestamp does too.
