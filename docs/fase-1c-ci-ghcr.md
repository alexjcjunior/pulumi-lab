# Fase 1C — CI, DevSecOps e GHCR

## Repositório e escopo

A implementação foi feita localmente em `feature/devsecops-hardening`, a partir de
`3643ab2`, preservando as alterações das fases 1A e 1B. Os fluxos do K3d, a
stack Pulumi e o laboratório Kind continuam separados da CI. O K3d e o MiniStack
ficaram desligados durante esta fase. A execução remota, o primeiro push de imagem
e o teste de pull real no Kubernetes aguardam autorização.

## Fluxo

```mermaid
flowchart LR
  T["Push na main ou feature · PR para main · manual"] --> V["Checkout e validações"]
  V --> S["Build único linux/amd64 · Trivy · gate HIGH/CRITICAL"]
  S -->|"Manual na main com publicação habilitada"| A["Artefato Docker · SHA-256 e ID"]
  A --> G["Validar e carregar · autenticar · publicar GHCR"]
  G --> D["Resumo com repository@sha256"]
```

- A CI usa runners hospedados `ubuntu-latest`. Validações incluem Pytest,
  Ruff check e format, ShellCheck, `bash -n`, Helm lint/template e Trivy para
  código, dependências Python, imagem e configuração. Actions são fixadas por
  SHA. Os controles bloqueantes falham diretamente. O job de segurança depende
  dos dois jobs de validação.
- Pushes na `main`, em `feature/**` e em `feature-*`, PRs com destino à
  `main` e `workflow_dispatch` acionam a CI. A concorrência cancela
  execuções antigas para o mesmo evento e ref. PR e push mantêm checks
  independentes, pois o PR pode validar a combinação com a base. Despachos
  manuais têm grupos separados.
- O job de publicação exige o repositório `alexjcjunior/pulumi-lab`,
  `workflow_dispatch` na `main`, `publish_image=true` e sucesso do job
  de segurança. O valor padrão é `false`. PRs e pushes não concedem o
  fluxo de publicação.
- `contents: read` é o padrão. `packages: write` existe somente no job
  de publicação, porque permissões de `GITHUB_TOKEN` são definidas por job.
  O token é entregue só ao passo de autenticação e push, via stdin. Checkout
  desabilita persistência de credenciais. Nenhuma credencial própria é
  necessária para o workflow. [Permissões do workflow](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax).

## Cadeia da imagem

A CI constrói uma imagem Linux AMD64 com labels OCI de origem, revisão,
versão e título e a analisa pelo ID Docker. Com autorização de publicação
e gate aprovado, exporta a mesma imagem em um arquivo tar junto ao SHA-256.
O artefato tem retenção de um dia. O job seguinte confere o SHA-256, executa
`docker load`, compara o ID carregado ao ID aprovado pelo gate e publica
`ghcr.io/alexjcjunior/pulumi-lab-nginx:sha-<commit completo>`. O job publicador
não faz checkout nem rebuild. O digest confirmado pelo push é apresentado
no resumo e como saída do job. A label `org.opencontainers.image.source`
associa o pacote ao repositório. Visibilidade e concessão de acesso do
workflow a um pacote preexistente devem ser verificadas no GitHub.
[Container registry e vínculo com repositório](https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-container-registry).

A tag `sha-<commit>` facilita descobrir a origem, mas o registry pode
reatribuir tags. O identificador imutável para deploy e rollback é
`repository@sha256:<digest do registry>`. O ID Docker usado para verificar
a transferência e o SHA do arquivo tar têm outros significados. Registre o
digest em valores de release para promover e reverter versões sem rebuild.

## Helm local e remoto

O padrão continua `pulumi-lab-nginx:1.0.0` e `IfNotPresent`, com o fluxo
offline existente após importação no K3d. Os scripts de deploy continuam
usando esse perfil. O chart aceita `repository`, `tag`, `digest` e
`pullPolicy`. Um digest SHA-256 válido tem precedência sobre a tag.

Após publicação aprovada e com o laboratório ativo, valide o render e
aplique no contexto exclusivo. Defina `GHCR_DIGEST` com o digest real
registrado pela CI antes de executar. Em pacote privado, o namespace
precisa de credenciais de pull configuradas no Kubernetes por canal
autorizado, fora dos valores versionados.

```bash
: "${GHCR_DIGEST:?Defina o digest registrado pela execução autorizada}"
KUBECONFIG_LAB="$HOME/.kube/pulumi-lab.yaml"
helm --kubeconfig "$KUBECONFIG_LAB" upgrade --install lab-web helm/nginx \
  --namespace helm-lab --create-namespace --atomic --wait --timeout 5m \
  --set-string image.repository=ghcr.io/alexjcjunior/pulumi-lab-nginx \
  --set-string image.digest="$GHCR_DIGEST" --set image.pullPolicy=IfNotPresent
kubectl --kubeconfig "$KUBECONFIG_LAB" -n helm-lab rollout status deployment/lab-web-nginx
```

Para reverter, aplique novamente os valores de release com o digest
anterior aprovado e confirme rollout, duas réplicas e HTTP. Em rollout
local, execute o script de deploy com o chart padrão e a imagem importada.

## Investigação Azure SAS

O `pulumi-aws` 7.55.0 contém dois exemplos de documentação no módulo
gerado `datasync/location_azure_blob.py`. A análise do AST confirmou
que as duas ocorrências estão dentro de docstrings, com campos de
expiração vencidos. O Trivy marcou também a cópia em bytecode, totalizando
quatro alertas no scan da árvore local. O wheel 7.58.0, versão pública mais
nova na consulta, mantém as mesmas docstrings e duas detecções na fonte.
Nenhum desses arquivos consta do histórico Git local consultado. A
`.venv` é ignorada. A análise não encontrou evidência de credenciais
ativas do laboratório ou risco de exposição desses arquivos no Git.
Nenhuma alteração de versão, regra de detecção ou exceção de segurança
foi introduzida por causa dos exemplos. [pulumi-aws 7.58.0](https://pypi.org/project/pulumi-aws/7.58.0/).

A varredura do código candidato ao Git reproduz o escopo do checkout
da CI. A segurança das dependências é medida separadamente com o
inventário de dependências instaladas, incluindo as transitivas. Não
publique saídas de scanner que possam conter amostras de valores.

## Evidências locais de 25/12/2026

| Validação | Resultado |
| --- | --- |
| Pytest, Ruff Check e Ruff Format | 17 testes aprovados, três avisos, 15 arquivos já formatados |
| ShellCheck, Bash, YAML e Actionlint | Aprovados; Actionlint 1.7.12 com checksum oficial conferido |
| Helm lint e templates | Aprovados nos modos local, GHCR com tag e GHCR com digest; digest malformado rejeitado |
| Docker Build | Linux AMD64 sem cache de etapas; imagem de teste identificada localmente como `sha256:869de9caa9a5e64e02dda28b1396aaf823fb992c4d8a072dd2aecda6efa80242` |
| Trivy filesystem da árvore candidata | Zero vulnerabilidades HIGH/CRITICAL e zero segredos detectados |
| Trivy inventário instalado, imagem, chart e manifesto renderizado | Zero achados HIGH/CRITICAL |
| Security gate negativo | Falhas de build, filesystem, imagem e configuração bloquearam o gate; scanner pulado e ID divergente também foram rejeitados |
| Trivy com manifesto de teste restrito à validação local | Três achados HIGH provocaram saída 1 |
| Preservação do artefato | SHA-256 do tar conferido e mesmo ID Docker após `docker load`; sem autenticação no GHCR |
| Git | `git diff --check` aprovado; oito revisões consultadas, sem cópia dos valores dos exemplos Azure SAS |

O scan complementar manteve CVE-2026-4738 MEDIUM (zlib na imagem),
CVE-2025-71176 MEDIUM (Pytest nas dependências locais) e os apontamentos
KSV-0020 e KSV-0021 LOW ligados ao UID/GID. Permanecem registrados, sem
alterar o nível bloqueante HIGH/CRITICAL. O hash da imagem acima é uma
evidência local de teste e ainda não há digest publicado pelo GHCR.

O status final mostrou MiniStack, K3d definitivo e PoC desligados,
`devops-lab` ativo e stack `dev` com 33 recursos. A checagem da definição
do job publicador e os testes negativos foram locais; nenhum job remoto
ou operação de publicação foi disparado.

## Commits e aprovação

Sugestão para separar o trabalho local em dois commits, selecionando hunks
individuais dos documentos compartilhados:

1. `feat: migrate Pulumi Lab workloads to standalone K3d`
2. `ci: gate GHCR publishing on validated and scanned images`

Após autorização, publique a feature com
`git push -u origin feature/devsecops-hardening`. Confira o resultado do
workflow no SHA enviado. Abra PR com destino a `main` e compare mudanças
e checks antes de pedir aprovação de merge. Depois de revisão, merge
autorizado e CI aprovada na `main`, a primeira publicação ainda exige
autorização e despacho manual nessa branch com `publish_image=true`.
Registre o digest produzido, a associação e a visibilidade do pacote.

### Critérios antes da Fase 1D

- CI remota aprovada no SHA revisado, com comportamento de falha confirmado.
- Publicação autorizada e bem-sucedida, digest registrado e pacote associado.
- Pull pelo digest confirmado em teste autorizado no K3d definitivo, com
  identidade da imagem, duas réplicas, probes, HTTP e rollback por digest.
- Somente após essa validação e autorização da Fase 1D, instalar ArgoCD e
  testar sincronização, drift e reconciliação. A CI publica artefatos e
  o futuro controlador GitOps aplica o estado desejado.
