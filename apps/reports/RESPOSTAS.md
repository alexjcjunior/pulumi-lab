# Respostas comentadas dos exerc?cios

1. Para nomes repetidos, defina antes se a regra ? por nome, tipo ou usu?rio.
   Consulte e insira sob o mesmo lock para evitar duas cria??es simult?neas.
2. Ordene uma c?pia retornada pelo reposit?rio usando `created_at`; assim a
   ordena??o n?o modifica o dicion?rio interno.
3. Crie duas inst?ncias de `create_app()` com seus respectivos lifespans.
   Um relat?rio criado na primeira n?o deve aparecer na segunda.
4. Acrescente um par?metro opcional ao endpoint e filtre a c?pia dos
   registros. Teste filtro ausente, correspond?ncia e resultado vazio.
5. Envie um corpo exatamente no limite e outro um byte acima. O primeiro
   deve chegar ao endpoint e o segundo deve receber 413, inclusive quando
   o corpo chega fragmentado e sem Content-Length.
