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

- `GET /patients`: lista resumida, sem endereço nem anamnese.
- `GET /patients/{id}`: ficha completa.
- `POST /patients`: cadastra. Repetir o mesmo `client_request_id` atualiza o
  registro criado em vez de duplicar (`200` em vez de `201`).
- `PATCH /patients/{id}`: altera somente os campos enviados; `null` limpa um
  campo opcional.
- `DELETE /patients/{id}`: exclui (`204`).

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
