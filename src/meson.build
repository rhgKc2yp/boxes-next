sources = files() 
subdir('ui')

sources += [
  'libvirt-broker.vala',
  'machine.vala',
  'main.vala',
  'source-media.vala',
  'vm-creator.vala',
  'application.vala',
]

# Hide compiler warnings for valac generated C code
add_global_arguments(['-Wall',
                      '-Wno-pointer-sign',
                      '-Wno-deprecated-declarations',
                      '-Wno-unused',
                      '-Wno-incompatible-pointer-types',
                      '-Wno-discarded-qualifiers'],
                     language: 'c')

executable('gnome-boxes', sources,
  dependencies: dependencies,
       install: true,
  include_directories: config_h_dir,
)
