# Respostas comentadas

- Fundamentos: a lista devolvida cont?m os registros dispon?veis naquele instante. O dicion?rio permanece encapsulado.
- Objetos: cada Repository cria seu pr?prio lock e mapa. Duas inst?ncias n?o compartilham dados.
- Tipos: trate None explicitamente. Uma busca ausente gera 404 e um UUID inv?lido gera 422.
- FastAPI: a cria??o retorna 201. O decorator registra a rota e Depends fornece o reposit?rio.
- Pydantic: espa?os s?o removidos e campos inv?lidos s?o rejeitados antes da l?gica da rota.
- Concorr?ncia: lock protege threads de um processo. Processos separados precisam de armazenamento compartilhado.
- Testes: cobertura informa linhas executadas, n?o prova aus?ncia de falhas ou qualidade de todos os cen?rios.
- SRE: liveness detecta processo ativo; readiness sinaliza se a inst?ncia est? pronta para receber tr?fego.
