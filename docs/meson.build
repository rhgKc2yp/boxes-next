valadoc = find_program('valadoc', required: true)

valadoc_pkgs = []
foreach dep : dependencies
  valadoc_pkgs += '--pkg=' + dep.name()
endforeach

vala_sources = []
foreach source : sources
  vala_sources += source.full_path()
endforeach

docs_dir = join_paths(meson.current_build_dir(), 'src')
custom_target('generate-docs',
  input: vala_sources,
  output: 'src',
  command: [valadoc,
    '-o', docs_dir,
    '--package-name=Boxes',
    '--package-version=48.alpha',
    '--vapidir=', join_paths(src_dir, 'config.vapi'),
    valadoc_pkgs,
    '@INPUT@'
  ],
)
