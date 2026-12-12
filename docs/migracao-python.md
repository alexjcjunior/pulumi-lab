# Migração para Python e Bash

O programa TypeScript original declarava 31 recursos AWS simulados. O checkpoint local inclui também o recurso raiz da stack e o provider AWS padrão. A migração usa o mesmo nome de projeto (`pulumi-lab`), a mesma stack (`dev`) e o backend local já configurado. O SDK `pulumi-aws` foi fixado em `7.55.0`, a mesma versão do provider usado pelo programa TypeScript. Os nomes lógicos, tipos, parent implícito, inputs e chaves de outputs foram preservados. As dependências de dados continuam representadas por Outputs, junto às dependências explícitas dos NAT Gateways, do cluster e do Node Group.

A configuração Python mantém `delete_before_replace=True` nos dois recursos EKS. A retenção dos URNs depende dos mesmos nomes, tipos, projeto, stack e parent.

## Comparação offline

O programa Python executado com mocks coincidiu com os 31 URNs AWS e os 27 nomes de outputs do checkpoint local. Na comparação dos inputs explícitos, apareceram duas diferenças anteriores à migração:

| Recurso | Tag Name no checkpoint | Tag Name no TypeScript e no Python |
| --- | --- | --- |
| nat-gateway-1 | pulumi-nat-1 | pulumi-nat-gateway-1 |
| nat-gateway-2 | pulumi-nat-2 | pulumi-nat-gateway-2 |

O comparativo ignora metadados de defaults do provider.

## Validação do corte

Preview da stack dev informado e aprovado pelo responsável pelo laboratório:

- 2 atualizações apenas das tags Name dos NAT Gateways da tabela.
- 30 recursos sem alterações.
- Nenhuma criação, exclusão ou substituição.

O corte removeu o legado TypeScript e os manifests npm. O preview foi usado como evidência de planejamento. As alterações de tags ainda precisam ser aplicadas separadamente caso se deseje atualizar a stack.

## CI

O GitHub Actions usa runners hospedados para Ruff, Pytest, ShellCheck, sintaxe Bash, Helm lint e Helm template. A CI usa mocks e renderização local do chart. O provisionamento e o deploy são operações locais.
