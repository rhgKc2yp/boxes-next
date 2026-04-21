sources += files(
  'collection-page.vala',
  'console-page.vala',
  'display-page.vala',
  'error-page.vala',
  'machine-actions-menu.vala',
  'memory-row.vala',
  'window.vala',
)

subdir('machine-creator')
subdir('machine-properties')

blueprints = custom_target(
  input: files(
    'machine-creator/machine-creator-dialog.blp',
    'machine-creator/os-row.blp',
    'machine-creator/os-selection-page.blp',
    'machine-properties/machine-properties-dialog.blp',
    'machine-properties/snapshot-page.blp',
    'machine-properties/snapshots-page.blp',
    'machine-properties/storage-page.blp',
    'collection-page.blp',
    'collection-item.blp',
    'console-page.blp',
    'display-page.blp',
    'error-page.blp',
    'global-menu.blp',
    'machine-actions-menu.blp',
    'memory-row.blp',
    'window.blp',
  ),
  output: '.',
  command: [
    blueprint_compiler,
    'batch-compile',
    '@OUTPUT@',
    '@CURRENT_SOURCE_DIR@',
    '@INPUT@',
  ],
)

gresource_conf = configuration_data()
gresource_conf.set('appid', application_id)
gresource = gnome.compile_resources('gnome-boxes-resources',
  configure_file(
    input: 'gnome-boxes.gresource.xml.in',
    output: 'gnome-boxes.gresource.xml',
    configuration: gresource_conf,
  ),
  c_name: 'gnome_boxes',
  export: true,
  dependencies: blueprints,
  source_dir: meson.current_build_dir(),
)
