# INC-002: incidente de disponibilidade do K3s e substituição do EKS

## Sintomas e impacto

Após o desligamento do ambiente, o MiniStack recuperou os metadados persistidos dos recursos AWS simulados. O contêiner K3s associado ao EKS desapareceu. A API EKS ainda retornava `ACTIVE` enquanto a API Kubernetes estava indisponível, o que impedia a administração do cluster e o acesso aos workloads pela API.

A causa raiz da perda do K3s e o comportamento da sua persistência após desligamento seguem em investigação. Os volumes configurados no Compose pertencem ao MiniStack. A presença dos volumes e o status `ACTIVE` do EKS descrevem partes do ambiente diferentes do ciclo de vida do contêiner K3s.

## Conflito na substituição

Uma tentativa de substituir o cluster e o Node Group pelo Pulumi retornou HTTP 409, `ResourceInUseException: Cluster already exists with name: pulumi-lab-eks`. A criação do substituto ocorreu enquanto o simulador ainda mantinha o cluster com o mesmo nome.

A configuração atual usa `delete_before_replace=True` em Python (antes `deleteBeforeReplace: true` em TypeScript) nos dois recursos. O Node Group referencia o nome do cluster e inclui o cluster em `depends_on`. Para uma substituição dos dois, a ordem pretendida é excluir o Node Group, excluir o EKS, criar o EKS e criar o Node Group. Essa mudança trata a colisão de nomes. A investigação sobre a perda do K3s permanece aberta.

## Recuperação por recriação

A recuperação integral do laboratório consiste em executar `pulumi destroy --stack dev` com o MiniStack acessível e em seguida executar `pulumi up --stack dev` para recriar os recursos. Esse procedimento é destrutivo. Revise um preview de destruição e outro de criação antes das respectivas etapas, confirme que o endpoint é local e aguarde o término da destruição antes da recriação.

Após a recriação, consulte o status pela API EKS simulada, confirme o contêiner e a porta com Docker, gere novamente o kubeconfig e valide `/readyz` e `kubectl get nodes`. Reinstale o chart Helm se precisar restaurar o workload. A recriação recupera o ambiente descartável. A retenção dos dados anteriores depende da persistência do K3s, que ainda precisa ser caracterizada.

## Investigação pendente

- Registrar eventos e logs do Docker e do MiniStack antes e depois de parar, reiniciar ou remover o simulador.
- Identificar a política de reinício, os mounts e o armazenamento do contêiner K3s.
- Comparar a recuperação da API simulada com a prontidão do Kubernetes em cada cenário.

Na validação final da migração, o MiniStack respondeu HTTP 200 e o EKS retornou ACTIVE, enquanto o contêiner K3s correspondente não estava em execução. O diagnóstico sinalizou a inconsistência. O caso segue em investigação.

Em 21/12/2026, o INC-002 foi reproduzido novamente. O MiniStack estava saudavel e devolveu EKS ACTIVE, mas o container K3s correspondente nao estava em execucao. O preview com refresh mostrou somente duas atualizacoes de tags dos NAT Gateways e 30 recursos sem alteracoes. A causa raiz da perda do K3s e sua persistencia continuam em investigacao.

A recuperação autorizada em 21/12/2026 excluiu e recriou exclusivamente a stack pulumi-lab/dev, com 32 recursos em cada operação. O K3s passou a responder em 16446, com um node Ready e a aplicação NGINX disponível. A perda de persistência do K3s permanece em investigação.

A inspeção do código da imagem MiniStack instalada confirmou que o shutdown e o boot recolhem contêineres gerenciados, incluindo os volumes anônimos, e o estado EKS persistido descarta o identificador Docker do K3s. O modo completo foi bloqueado por decisão de preservar os volumes. Veja [gerenciamento do laboratório](gerenciamento-laboratorio.md). A solução para a persistência do K3s permanece pendente.

## Separação do ciclo de vida em 25/12/2026

A aplicação passou a rodar no K3d dedicado. O registro de EKS simulado
continua separado e pode aparecer como `ACTIVE` mesmo sem o K3s legado.
A análise de persistência do K3s gerenciado pelo MiniStack permanece aberta.
Consulte o [gerenciamento do laboratório](gerenciamento-laboratorio.md)
para o fluxo de parada, retomada e diagnóstico do K3d.

A [Fase 1A](fase-1a-k3d.md) testa persistência e recuperação em um segundo
cluster K3d isolado. A análise do INC-002 continua aplicável ao runtime K3s
gerenciado pelo MiniStack. Os 33 recursos Pulumi registrados foram
preservados durante a prova.

## Contorno arquitetural da Fase 1B

O K3d definitivo `pulumi-lab` executa os workloads com armazenamento
próprio. O EKS e o Node Group simulados permanecem para fins educacionais.
O INC-002 foi contornado pelo desacoplamento. A limpeza do K3s legado pelo
MiniStack permanece uma limitação do simulador. Consulte o
[relatório de migração](fase-1b-migracao-k3d.md).
