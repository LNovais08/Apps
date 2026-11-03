# API do Meu Consultório

A API valida as sessões administrativas e envia notificações Firebase Cloud Messaging (FCM) para cada consulta ativa do dia e dispositivo registrado. Consultas canceladas são ignoradas. O agendador verifica consultas a cada 5 minutos e também às 07:00, no fuso `America/Sao_Paulo` por padrão. O SQLite registra os envios para evitar duplicações no mesmo dia.

## Configuração do Firebase

1. Habilite Firebase Cloud Messaging e Firebase Authentication no projeto.
2. Em **Authentication → Sign-in method**, habilite **Email/Password** para a administradora e **Anonymous** para o registro de dispositivos. Não habilite cadastro público no app.
3. Crie a conta da administradora no Firebase Console. No ambiente seguro que tem a credencial de serviço, conceda o papel:

   ```powershell
   python set_admin_role.py --email "administradora@exemplo.com"
   ```

   O comando preserva outras custom claims, define `role=admin` e revoga sessões anteriores. A administradora deve entrar novamente para receber um token atualizado.
4. Configure a URL HTTPS confiável em `Firebase/app_config.json` antes de distribuir o app. No desktop, também pode definir `MEU_CONSULTORIO_API_URL`. O login fica desabilitado sem uma URL válida.
5. Mantenha a credencial de serviço fora do repositório. Configure `FIREBASE_SERVICE_ACCOUNT` apenas no servidor/ferramenta local. A chave Firebase de cliente é lida de `Firebase/google-services.json` ou de `FIREBASE_WEB_API_KEY`.
6. Instale as dependências em `requirements-api.txt` e inicie a API em um processo permanente, com apenas um worker, no ambiente/volume que contém `db/clinica.db`.

O app não oferece cadastro de usuários. As telas administrativas só são exibidas após o backend validar o ID token Firebase e a claim `role=admin`. A recuperação de senha é feita pelo Firebase. O ID token e o refresh token do app ficam apenas em memória; ao reiniciar, a administradora deve entrar novamente. Sair revoga os refresh tokens da conta no Firebase, encerrando também outras sessões dessa conta.

## Registro e renovação do token FCM

O serviço Flutter em `extensions/flet_firebase_messaging` solicita a permissão de notificações e obtém o token de envio com `FirebaseMessaging.instance.getToken()`. Para registrar o dispositivo, envia à API:

```json
{
  "fid": "firebase-installation-id",
  "fcm_token": "firebase-cloud-messaging-token"
}
```

O FID identifica a instalação para que a API atualize o token existente quando o Firebase emitir outro; ele **não é** usado como destinatário da notificação. A inscrição `onTokenRefresh` envia o token novo e substitui o anterior. Tokens que o Firebase reporta como não registrados ou incompatíveis com o projeto são removidos do banco.

Registros antigos com o tipo `firebase_installation_id` são migrados na primeira abertura da API: o FID passa a ser o identificador estável, e o token FCM novo é salvo quando o app Android se registrar novamente. Registros que não puderem ser identificados com segurança não são enviados como se fossem tokens.

## Android

O app Firebase Android é `br.com.lnovais.agendamentos`, configurado em `pyproject.toml`; `Firebase/google-services.json` deve corresponder a esse pacote. O app usa uma sessão anônima Firebase somente para `POST /devices`; isso não dá acesso administrativo.

Na pasta `Sistemas_Python/Agendamentos`, instale a extensão durante o desenvolvimento com:

```powershell
pip install -e extensions/flet_firebase_messaging
```

O serviço Dart precisa estar incluído no cliente personalizado Flet. Use `flet debug android -d <device-id>` ou compile com `flet build apk`; o cliente padrão de `flet run` não inclui a extensão. No Android 13+, aceite a permissão de notificações. No desktop, notificações ficam desativadas.

O conteúdo visível não inclui o nome do paciente, por privacidade. Com o app em segundo plano, o Android mostra a notificação; em primeiro plano, o app informa a chegada na área de status. O toque abre o app, mas ainda não navega até a consulta.

## Endpoints

- `GET /health`: verifica se a API está disponível.
- `GET /auth/me`: valida a sessão e a claim administrativa.
- `POST /auth/logout`: revoga as sessões Firebase da conta.
- `POST /devices`: registra ou substitui o token FCM do dispositivo. Exige um ID token Firebase anônimo (ou uma `X-API-Key` de integração confiável) e os campos `fid` e `fcm_token`.
- `POST /notifications/send-today`: dispara notificações pendentes de hoje; exige um ID token com `role=admin`.

A `X-API-Key` não concede permissão administrativa. Não coloque credenciais de serviço nem chaves de integração no app mobile. Use HTTPS e considere Firebase App Check para o endpoint de dispositivos.

Inicie a API com `uvicorn api:app --host 0.0.0.0 --port 8000`; a documentação fica em `/docs`. O agendador roda dentro do processo, portanto mantenha o servidor ativo e não execute múltiplos workers ou instâncias usando o mesmo banco.

**Limitação atual:** as telas de agenda e pacientes ainda não estão conectadas a essa API/banco compartilhado. O envio FCM poderá ser testado com consultas que estejam no banco da API; conectar as telas e migrar os dados é uma etapa posterior.
