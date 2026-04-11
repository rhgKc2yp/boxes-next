sources = files() 
subdir('ui')

sources += files(
  'libvirt-broker.vala',
  'libvirt-storage.vala',
  'machine.vala',
  'main.vala',
  'osinfo-db.vala',
  'source-media.vala',
  'spice-agent.vala',
  'vm-info.vala',
  'vm-editor.vala',
  'vm-creator.vala',
  'vm-metadata.vala',
  'vm-storage.vala',
  'application.vala',
)

# Hide compiler warnings for valac generated C code
add_global_arguments(['-Wall',
                      '-Wno-pointer-sign',
                      '-Wno-deprecated-declarations',
                      '-Wno-unused',
                      '-Wno-incompatible-pointer-types',
                      '-DGETTEXT_PACKAGE="' + meson.project_name() + '"',
                      '-Wno-discarded-qualifiers'],
                     language: 'c')

config_vapi = valac.find_library('config', dirs: src_dir)
executable('gnome-boxes',
  sources + gresource + logos_gresource,
  dependencies: dependencies + config_vapi,
  install: true,
  include_directories: config_h_dir,
)
