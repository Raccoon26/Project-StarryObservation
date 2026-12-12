# Direction calibration and manual mode

The app presents an independent sensor quality state and reference label. When the magnetic solution is weak or interference is suspected, move away from magnets and metal and slowly move the device. The user can allow the SDK's system guidance on eligible magnetic or true-north frames. The app never marks the sensor more accurate in response to the button alone.

Manual azimuth and altitude use a true-north basis, direct numeric input and accessible five-degree adjustments. Azimuth wraps near north. Altitude is bounded by the horizon coordinate domain. Reset restores north and zero altitude. Only the last valid manual angles persist between launches. An invalid preference falls back safely. A separate optional observer location supports a current offline Sun calculation in the same route.

For a known physical direction, point the nominal rear axis at it and select alignment to the entered manual direction. The resulting shortest 3D rotation is an explicit user correction. Alignment expires after five minutes and resets on frame or session changes, leaving automatic mode, screen rotation, manual observer changes, substantial changes in the OS true-minus-magnetic relationship, invalid samples, stale data or incompatible quality. It stays in memory. Its independent error bound is unknown.

Without a trustworthy device pose the card offers manual angles and states why. A magnetic or relative heading remains labeled until a known reference is established. The app ships no local magnetic-field model. Manual alignment is the offline reference alternative when native true north is unavailable.
