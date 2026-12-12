# Sky projection and coordinate policy

The local vector axes are east, north and up. Sky azimuth increases clockwise from north. A DEV-06 pose maps fixed device axes to the local frame. Compose it with screen orientation and use the inverse to get screen camera coordinates `(x, y, z)`. Forward is `-z`. The UI uses positive Y downward. Reading direction never changes these signs.

| Projection | Formula before pixel scaling | Range and distortion |
|---|---|---|
| Perspective (gnomonic) | `(x, y)/(-z)` | Front hemisphere only. Great circles are straight. Radial scale diverges at 90° from the center. |
| Stereographic (default wide angle) | `(x, y)/(1-z)` | Excludes the antipode. Preserves local angles. Size grows toward the antipode. A wide rectangle can include more than a hemisphere across a diagonal. |

The input FOV spans 15°–160° across the shorter edge. Its projection-plane radii are `tan(FOV/2)` and `tan(FOV/4)`. Points outside the rectangle or at a projection singularity are culled. A spherical bounding cap around the viewing axis contains the screen diagonal. Each nonempty 10° azimuth/altitude cell enlarges that cap by a conservative 10° bound. Unit vectors avoid numerical discontinuities at the 0° seam. Short, sampled linework clips to the rectangle. Antipodal edges are refused unless the provider supplies an explicit intermediate path. A catalog boundary along a small circle needs samples along its intended locus.

Geometric horizon and cardinal labels require no observer. Equatorial grids and all plotted Solar System objects require a real input context. At zenith and nadir the bearing can be undefined. At a geographic pole, the specified longitude establishes an explicit plotting meridian, cardinal markers are suppressed, and the chart does not track device north. No model output is evidence of atmospheric visibility, actual observing conditions or detection by a camera. Keep the solar safety warning on selection and in manual direction controls. [Coordinate and time contract](ASTRONOMY_COORDINATE_SYSTEMS.md) · [Orientation contract](ORIENTATION_COORDINATE_SYSTEMS.md)
