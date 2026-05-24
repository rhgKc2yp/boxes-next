valadoc = find_program('valadoc', required: true)

valadoc_pkgs = []
foreach dep : dependencies
  valadoc_pkgs += '--pkg=' + dep.name()
endforeach

vala_sources = []
foreach source : sources
  vala_sources += source.full_path()
endforeach

foreach source : libvm_sources
  vala_sources += source.full_path()
endforeach

run_target(
  'generate-docs',
  command: [
    valadoc,
    '-o', meson.current_build_dir(),
    '--force',
    '--package-name=Boxes',
    '--package-version=' + meson.project_version(),
    '--pkg=config',
    '--vapidir=' + src_dir,
    valadoc_pkgs,
    vala_sources,
  ],
)
