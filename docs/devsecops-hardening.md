# DevSecOps e hardening do NGINX

## Implementação

O Dockerfile parte de `nginx/nginx-unprivileged:stable-alpine` fixado pelo digest `sha256:b21a4fb0c5ab736b3f6f6f268d1b99880a1e5b3d45bab58791280ec317aaa25d`. O Alpine 3.24.4 utiliza os repositórios v3.24 de main e community. O primeiro build falhou porque `apk upgrade` interpretou as restrições como nomes de pacotes. A instalação com `apk add --no-cache --upgrade` resolveu a sintaxe e instalou os três pacotes na versão mínima corrigida `1.37.0-r35`. O usuário final é 101:101.

```bash
docker build -t pulumi-lab-nginx:1.0.0 docker/nginx
trivy image --scanners vuln --severity HIGH,CRITICAL --exit-code 1 pulumi-lab-nginx:1.0.0
helm lint helm/nginx
helm template lab-web helm/nginx --namespace helm-lab
trivy config --severity HIGH,CRITICAL --exit-code 1 helm/nginx
./scripts/deploy.sh
```

O script de deploy valida o K3d definitivo, verifica a imagem e o chart
com Trivy e usa `k3d image import` quando a imagem local ainda não está
presente no containerd. O Helm instala ou atualiza `lab-web` em `helm-lab`
com `--atomic`. O chart permite usar uma imagem remota por digest sem
alterar o padrão de deploy local.

## Comparação de segurança

Trivy 0.76.0, base principal de 21/12/2026, 07:15 UTC. Comparação de todas as severidades.

| Alvo | CRITICAL | HIGH | MEDIUM | LOW |
| --- | ---: | ---: | ---: | ---: |
| Base stable-alpine | 0 | 9 | 7 | 3 |
| Imagem pulumi-lab-nginx:1.0.0 | 0 | 0 | 1 | 0 |
| Helm antes | 0 | 3 | 4 | 7 |
| Helm depois (renderizado em helm-lab) | 0 | 0 | 0 | 2 |

As ocorrências HIGH de CVE-2026-124747, CVE-2026-140044 e CVE-2026-38754 desapareceram após atualizar busybox, busybox-binsh e ssl_client de 1.37.0-r31 para 1.37.0-r35. A imagem ainda tem CVE-2026-4738 MEDIUM em zlib 1.3.2-r1, com correção indicada pelo Trivy em 1.4-r0. O ambiente Python instalado conserva a vulnerabilidade MEDIUM CVE-2025-71176 em Pytest 8.4.2, com versão corrigida indicada 9.0.3. O gate em HIGH/CRITICAL passou.

Os apontamentos LOW KSV-0020 e KSV-0021 decorrem de UID e GID 101, que correspondem ao usuário nginx da imagem base. O processo usa identidade não privilegiada, capabilities vazias, seccomp RuntimeDefault e filesystem raiz somente leitura. Os dois apontamentos permanecem visíveis nos scans.

## Runtime e CI

O chart expõe HTTP na porta 8080, Service ClusterIP 80 e monta /tmp em emptyDir com limite de 64Mi. As três probes HTTP podem ser configuradas em values.yaml, com startup habilitando readiness e liveness após a inicialização. O token de service account não é montado. Recursos de CPU e memória permanecem definidos.

A CI mantém Python, Ruff, Pytest, ShellCheck, sintaxe Bash e Helm.
Trivy avalia filesystem, dependências, imagem e configuração. Qualquer
falha bloqueante impede a publicação. A publicação manual na `main`
transfere o artefato verificado ao job com `packages: write` e registra
o digest do GHCR após o push. A configuração local e o estado da
validação remota estão no [relatório da Fase 1C](fase-1c-ci-ghcr.md).

## Evidências locais em 21/12/2026

- Build e versões dos três pacotes confirmados. Docker com read-only, tmpfs, cap-drop ALL e no-new-privileges retornou HTTP 200. UID/GID 101 e CapEff/CapPrm zero.
- Ruff check/format, Pytest (17 aprovados), ShellCheck, sintaxe Bash, Helm lint/template e Trivy filesystem/config/image passaram no gate local.
- Helm lab-web, revisão 2, deployed em helm-lab. Deployment e ReplicaSet 2/2, dois pods Running, sem reinícios. O Service preservou o nome e seletor.
- Os dois contêineres apresentaram UID/GID 101, CapEff/CapPrm zero, NoNewPrivs=1, Seccomp=2, raiz montada ro e ausência do token de service account. Ambos tinham started=true e ready=true, e os logs registraram respostas HTTP 200 a kube-probe/1.31. O smoke test pelo Service retornou HTTP 200.
- A persistência do K3s no INC-002 segue em investigação. A recuperação e o import local devem ser repetidos se o contêiner desaparecer.

Referências: [Imagem NGINX unprivileged](https://github.com/nginx/docker-nginx-unprivileged), [pacotes Alpine v3.24](https://pkgs.alpinelinux.org/packages?arch=x86_64&branch=v3.24), [setup-trivy](https://github.com/aquasecurity/setup-trivy).
