{{flutter_js}}
{{flutter_build_config}}

// A tab refreshing after a deployment must load the matching Dart application.
const warehouseBuild = {{flutter_service_worker_version}};
if (warehouseBuild) {
  for (const build of _flutter.buildConfig.builds) {
    if (build.mainJsPath) build.mainJsPath += '?v=' + encodeURIComponent(warehouseBuild);
  }
}
_flutter.loader.load();
