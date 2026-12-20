# frozen_string_literal: true

D = Steep::Diagnostic

strict = lambda do |severity|
  severity[D::Ruby::UndeclaredMethodDefinition] = :error
  severity[D::Ruby::FallbackAny] = :error
  severity[D::Ruby::UnknownConstant] = :error
end

target :common do
  signature 'boards/common/sig', 'steep/stubs'
  check 'boards/common/lib'
  collection_config 'rbs_collection.yaml'
  configure_code_diagnostics(D::Ruby.strict, &strict)
end

target :impostor do
  signature 'boards/impostor/sig', 'steep/stubs'
  check 'boards/impostor/lib'
  collection_config 'rbs_collection.yaml'
  configure_code_diagnostics(D::Ruby.strict, &strict)
end
