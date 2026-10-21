/// Build-time switch for features that are out of the v1 MVP scope: coach and
/// clients, paywall, subscription, trial-ending flow and held AI edits.
/// The views and view-model logic stay in the repo; only entry points are hidden.
/// See docs/spec/MVP.md §2.
const bool kBusinessFeatures = false;
