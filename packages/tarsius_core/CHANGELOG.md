## Unreleased

* Add `SeriesStats`, `seriesStats`, `seriesStatsFor` and `seriesToCsv` (per-series last/min/max/avg and raw-data CSV export).
- Security: role assignments with an application but no organization, or an
  environment without both organization and application, no longer authorize
  access. Migrate legacy assignments by supplying their owning parent scope.

## 0.0.1

*  Describe initial release.
