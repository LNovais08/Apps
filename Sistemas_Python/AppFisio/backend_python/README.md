# AppFisio API

## Iniciar no Windows

A tarefa **Iniciar AppFisio no navegador** do workspace inicia a API em segundo
plano e depois o app Flutter. Se a API já estiver ativa, a tarefa reutiliza-a.

Para iniciar a API manualmente, no PowerShell, na pasta `backend_python`:

```powershell
.\.venv\Scripts\Activate.ps1
python -m uvicorn app.main:app --host 127.0.0.1 --port 8000 --reload
```

Mantenha esse terminal aberto enquanto usa a API. Confirme que iniciou acessando
`http://127.0.0.1:8000/health`; a resposta esperada e `{"status":"ok"}`.

O script `start_api.ps1` é usado pela tarefa do workspace e requer o ambiente
Python em `backend_python\.venv`.

A documentacao interativa fica em `http://127.0.0.1:8000/docs`.

O banco SQLite e criado em `backend_python\appfisio.db` no primeiro cadastro.
Defina `APPFISIO_DATABASE_PATH` para escolher outro caminho.

## Autenticacao

- `POST /auth/register`: cria uma conta com nome, e-mail, CREFITO e senha.
- `POST /auth/login`: valida e-mail e senha.
- `POST /auth/google`: verifica o ID token Google no backend; para uma conta
  nova, solicita o CREFITO antes de criá-la.
- `POST /auth/password-reset`: retorna `501` enquanto um servico de e-mail
  para recuperacao nao estiver configurado; o app mostra esse erro sem afirmar
  que enviou uma mensagem.

As senhas sao armazenadas como hashes PBKDF2 com salt individual. A API ainda
nao implementa envio de e-mail para recuperacao de senha.

Cadastro e login (por senha ou Google) devolvem um token no cabeçalho
`X-Session-Token`. Ele expira em 8 horas, o banco guarda somente o hash e o app
o mantém apenas em memória: ao recarregar ou fechar o app é preciso entrar de
novo.

- `POST /auth/logout`: revoga o token enviado.

## Pacientes

Todas as rotas exigem `Authorization: Bearer <token>`, e cada profissional só
acessa os próprios pacientes (os demais retornam `404`).

- `GET /patients`: lista resumida dos ativos, sem endereço nem anamnese.
  Use `?archived=true` para os arquivados.
- `GET /patients/{id}`: ficha completa.
- `POST /patients`: cadastra. Repetir o mesmo `client_request_id` atualiza o
  registro criado em vez de duplicar (`200` em vez de `201`).
- `PATCH /patients/{id}`: altera somente os campos enviados; `null` limpa um
  campo opcional. Pacientes arquivados retornam `409`.
- `DELETE /patients/{id}`: arquiva (`204`); o prontuário e o histórico são
  mantidos.
- `POST /patients/{id}/restore`: restaura um paciente arquivado.

## Sessões

Mesma autenticação e isolamento por profissional.

- `GET /sessions`: agenda completa; `?patient_id=` filtra o histórico.
- `POST /sessions`: cria; repetir o `client_request_id` não duplica. Paciente
  arquivado retorna `409`.
- `PATCH /sessions/{id}`: altera horário, tipo, situação, sala ou observações.
  Não há exclusão: para desistir, use a situação `cancelled`.

## Participantes de Pilates

Os participantes são independentes dos pacientes e isolados por profissional.
Todas as rotas exigem autenticação:

- `GET /pilates/participants`: lista os participantes.
- `GET /pilates/participants/{id}`: consulta um participante.
- `POST /pilates/participants`: cadastra. Repetir `client_request_id` retorna
  o cadastro existente sem duplicá-lo nem sobrescrever alterações.
- `PATCH /pilates/participants/{id}`: altera somente os campos enviados.

O nome da turma no cadastro é texto opcional e informativo; ele não é
convertido automaticamente em vínculo.

## Turmas de Pilates

Rotas autenticadas, isoladas por profissional:

- `GET /pilates/classes` e `GET /pilates/classes/{id}`: consultam turmas;
  `?archived=true` lista as arquivadas.
- `POST /pilates/classes`: cadastra com `client_request_id` para repetição segura.
- `PATCH /pilates/classes/{id}`: altera turma ativa.
- `DELETE /pilates/classes/{id}`: arquiva sem excluir vínculos.
- `POST /pilates/classes/{id}/restore`: restaura a turma.
- `GET /pilates/classes/{id}/enrollments`: lista inscrições confirmadas e
  pessoas na lista de espera.
- `POST /pilates/classes/{id}/enrollments/{kind}/{person_id}`: inscreve um
  `participant` de Pilates ou um `patient` ativo, retornando `confirmed` ou
  `waiting`. Uma repetição não cria outra inscrição.
- `DELETE /pilates/classes/{id}/enrollments/{kind}/{person_id}`: remove a
  inscrição e preenche a vaga pela ordem da lista de espera.
- `POST /pilates/classes/{id}/participants/{participant_id}`: rota anterior de
  vínculo; retorna `409` se for necessário entrar na lista de espera.
- `GET /pilates/participants/{participant_id}/classes`: lista as inscrições
  do participante, incluindo lista de espera e turmas arquivadas.

A capacidade é o total de vagas; a quantidade disponível é calculada a partir
das inscrições confirmadas. Ao diminuir a capacidade, os primeiros inscritos
excedentes passam para o fim da lista de espera. Ao aumentá-la, a fila é
promovida pela ordem. Cadastros de paciente e participante continuam distintos:
é necessário evitar manualmente inscrever a mesma pessoa duas vezes.
Os vínculos anteriores são preservados na migração. Dias e horários antigos que
não puderem ser interpretados no formulário permanecem como texto.

## Frequência do Pilates

Cada aula tem um identificador próprio, data local, horário opcional e
deslocamento UTC em minutos; pode haver mais de uma aula no mesmo dia. As
marcações guardam nome de referência, tipo e identificador da pessoa. Seus
horários de registro e alterações são armazenados em UTC.

- `GET /pilates/classes/{id}/lessons` e `POST /pilates/classes/{id}/lessons`:
  consultam ou criam ocorrências. A criação recebe `lesson_date`,
  `lesson_time`, `utc_offset_minutes`, `people` e `historical_confirmed`.
- `GET /pilates/lessons/{id}`: consulta uma ocorrência com sua lista.
- `POST /pilates/lessons/{id}/people`: acrescenta pessoas à lista.
- `PATCH /pilates/lessons/{id}/attendance/{attendance_id}`: registra ou
  corrige `present`, `absent`, `late` ou `justified`.
- `GET /pilates/lessons/{id}/attendance/{attendance_id}/changes`: consulta
  o histórico de marcações e correções.
- `GET /pilates/attendance/history/{kind}/{person_id}`: consulta histórico de
  um participante ou paciente, incluindo turmas arquivadas.

Para aulas retroativas, a lista deve ser selecionada e confirmada manualmente
com `historical_confirmed: true`; inscrições atuais não comprovam a lista
histórica. Nas demais aulas, apenas inscrições confirmadas podem ser incluídas.
Arquivar ou desvincular não apaga frequências. Em turmas arquivadas, registros
existentes podem ser corrigidos, mas novas aulas, pessoas ou marcações
pendentes são bloqueadas até a restauração. Atrasos contam como presença e
justificadas como ausência, sem perder seus estados específicos.

Pagamentos permanecem demonstrativos. Use exclusivamente dados fictícios até
que as proteções necessárias para dados reais estejam concluídas.

## Conectar o Flutter

O Flutter usa `127.0.0.1:8000` no desktop/web e `10.0.2.2:8000` no emulador
Android. Para configurar outro endereco:

```powershell
Set-Location ..\app_flutter
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

`127.0.0.1` aceita conexoes somente deste computador. Em um dispositivo fisico,
inicie o backend com `--host 0.0.0.0` e passe o IP local do computador em
`API_BASE_URL`, permitindo a conexao na firewall. Use HTTPS fora do ambiente
local; trafego HTTP e permitido apenas nos builds Android de debug.

## Login com Google

O Google OAuth exige o mesmo **Web Client ID público** no Flutter e no backend.
Não coloque client secrets no app Flutter nem no repositório.

1. No Google Cloud Console, configure a tela de consentimento e crie um OAuth
   Client ID do tipo **Web application**. Adicione as origens JavaScript
   autorizadas `http://localhost` e `http://localhost:7357` para desenvolvimento,
   além da origem HTTPS de produção quando houver.
2. Crie também um OAuth Client ID do tipo **Android**, usando o application ID
   do app e o SHA-1 do certificado de assinatura usado no build.
3. Configure o Web Client ID como variável de ambiente do backend antes de
   iniciar a API:

   ```powershell
   $env:GOOGLE_OAUTH_CLIENT_ID = "seu-web-client-id.apps.googleusercontent.com"
   .\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000 --reload
   ```

4. Passe esse mesmo ID público ao compilar ou executar o Flutter:

   ```powershell
   # Web
   flutter run -d chrome --web-hostname localhost --web-port 7357 `
     --dart-define=GOOGLE_WEB_CLIENT_ID=seu-web-client-id.apps.googleusercontent.com

   # Android emulator
   flutter run --dart-define=GOOGLE_WEB_CLIENT_ID=seu-web-client-id.apps.googleusercontent.com
   ```

O botão Web usa a interface oficial do Google Identity Services. No Android,
o plugin usa o Web Client ID como `serverClientId`; a configuração OAuth Android
e o SHA-1 continuam necessários no Google Cloud Console. Sem o Web Client ID,
o login social permanece indisponível e apresenta uma mensagem de configuração.
Na primeira autenticação de uma conta nova, o app solicita o CREFITO; o backend
valida o token, exige e-mail Google verificado e associa a conta pela identidade
Google verificada.

## Testes

```powershell
python -m pytest -q
```

Os testes do Flutter ficam em `app_flutter\test` e rodam com `flutter test`.
