/// Approval-dependent features stay off in release builds, even when a build
/// define or constructor requests them. Debug and staging debug builds retain
/// their existing opt-in behavior.
bool releaseFeatureEnabled({
  required bool releaseBuild,
  required bool requested,
}) => requested && !releaseBuild;
