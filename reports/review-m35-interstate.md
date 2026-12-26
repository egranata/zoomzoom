# M3.5 independent I-90 survey review

Run `python3 tests/review/m35_interstate.py` from the repository root after preparing the source files and survey. The audit selects raw PBF ways independently with `.deps/usr/bin/osmium tags-filter .deps/geo/<state>-latest.osm.pbf 'w/ref=*90*' -f osm` for Montana, Idaho and Washington. It reconstructs travel from emitted sections and uses a separate WGS84 degree-length approximation. It also calls the builder in a temporary directory to test reproducibility and conflicting inputs.

| Check | Expected | Observed |
| --- | --- | --- |
| Ordered OSM node pairs, tags and direction | Westbound mainline between the two metro areas, contiguous through both borders | 7,149 edges on 667 ways. 1,593 edges unique to Montana, 1,888 to Idaho and 3,369 to Washington. The remaining 251 and 48 edges occur in both adjoining extracts at the respective borders. |
| Local projection changes | Node discrepancy under 25 mm, sample spacing at most 40 m plus 3 mm for rounding | Maximum 7.9 mm and 39.997 m respectively across 756.639 km |
| Elevation | 13 values per row in physical range, every center matches its DEM pixel allowing 0.002 pixels for inverse projection | 289,367 heights from 5.0 to 1,533.7 m. All 22,259 centers matched across 12 USGS tiles. |
| Cross-section continuity | All 13 coordinates and heights agree at every strip join | Initial lateral failure corrected. Exact matches at all 37 joins on rerun. |
| Integrity and regeneration | All sizes and SHA-256 values match, repeat build produces identical files | 759,675 compressed bytes across 38 strips, 766,285 bytes including catalog. Identical rebuild. |
| Disposable two-node fixtures | Reverse a negative one-way, reject conflicting state coordinates and direction, fail on a missing raster | Only the reverse edge was available. Conflict checks raised ValueError and the absent raster raised FileNotFoundError. |

The original issue reproduced by comparing each strip’s last section height vector with the next strip’s first. Incoming and outgoing headings selected different lateral locations on 23 of 37 joins. Strips 05 and 06 differed by up to 15.9 m despite matching center heights. The builder now emits a shared geographic transect. The regression checks the full endpoint coordinates as well as the heights.

This is a route survey. The storage figure excludes source data and playable meshes. The audit does not verify every interior lateral sample against a raster, bridge clearance, tunnel geometry, runtime streaming, turn restrictions on feeder streets or an end-to-end drive.
