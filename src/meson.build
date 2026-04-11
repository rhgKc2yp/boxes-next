sources = files()

config_vapi = valac.find_library('config', dirs: src_dir)

# Hide compiler warnings for valac generated C code
add_global_arguments(['-Wall',
                      '-Wno-pointer-sign',
                      '-Wno-deprecated-declarations',
                      '-Wno-unused',
                      '-Wno-incompatible-pointer-types',
                      '-DGETTEXT_PACKAGE="' + meson.project_name() + '"',
                      '-Wno-discarded-qualifiers'],
                     language: 'c')

subdir('ui')
subdir('libvm')

libvm = static_library(
  'vm',
  libvm_sources,
  dependencies: dependencies + config_vapi,
  include_directories: config_h_dir,
)

sources += files(
  'main.vala',
  'application.vala',
)

executable('gnome-boxes',
  sources + gresource + logos_gresource,
  dependencies: dependencies + config_vapi,
  include_directories: config_h_dir,
  link_with: libvm,
  install: true,
)
