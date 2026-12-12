# Device and sky coordinate systems

| Frame | Axes and units |
|---|---|
| Fixed device | +X toward the portrait right edge, +Y toward the portrait top edge, +Z out of the display |
| Screen basis | Screen X right and Y up, before converting to UI pixel Y down. Relative to fixed device, portrait is identity, UIKit landscape left rotates +90°, landscape right −90°, upside-down 180° about +Z. |
| Core Motion reference | +X points north for a north-referenced frame, +Y west and +Z up. The arbitrary frame keeps vertical and has an origin specific to the current session. |
| Local orientation | ENU. +X east, +Y north, +Z up, interpreted under the declared heading reference. |
| Astronomy | True-north azimuth increases clockwise from north toward east. Altitude increases up from the horizon. Interface angles are degrees and rotation axis-angle APIs use radians. |
| Nominal rear-camera look | Fixed device −Z. The display normal points along +Z. The device top and nominal rear look are distinct rays. Lens intrinsics and calibrated camera alignment belong to DEV-11. |

Core Motion attitude is consumed as reference-to-device and inverted to map a device vector into its reference. Agreement with the measured device gravity checks the convention for tilted poses, then the North-West-Up basis is rotated into ENU. Quaternion composition applies the right operand first. Unit rays convert with `atan2(east, north)` and `atan2(up, horizontal)`. Azimuth is undefined at zenith and nadir.

To consume a celestial ray, convert the true-north azimuth and altitude to ENU, then apply the inverse screen-to-local rotation. Relative and magnetic poses reject direct comparison to true-north astronomy. User alignment sets an explicit manually aligned reference. RTL changes reading order and controls. Sensor axes, azimuth, altitude and astronomical values use the same geometry in every locale.

Known-vector fixtures cover the four interface orientations, the two flat faces, independent vertical orientations and directions across north. Physical Core Motion axis orientation and the lens relationship remain hardware verification items. [Apple UIKit orientations](https://developer.apple.com/documentation/uikit/uiinterfaceorientation) · [Apple attitude](https://developer.apple.com/documentation/coremotion/cmattitude)
