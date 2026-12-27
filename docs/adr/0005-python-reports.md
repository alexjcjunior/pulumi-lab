# ADR-005 ? Python na Reports Platform

A Reports Platform adota Python e FastAPI, aproveitando o uso existente de
Pulumi e Boto3 e o ecossistema de testes e automa??o. A linguagem facilita
aprendizado, integra??o e manuten??o compartilhada entre infraestrutura e API.

Go oferece bin?rios est?ticos e concorr?ncia eficiente. Python reduz a
troca de contexto para este laborat?rio. A GIL limita paralelismo de threads
em cargas CPU-bound no CPython tradicional. Para I/O, usar async/await e
timeouts. Para CPU, avaliar processos ou bibliotecas nativas. O prot?tipo
usa um worker e mem?ria por processo; filas e banco ainda s?o planejados.
