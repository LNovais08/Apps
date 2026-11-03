# API de notificações mobile

A API usa Firebase Cloud Messaging (FCM) para enviar um push separado para cada consulta ativa do dia e para cada dispositivo Android registrado. Consultas canceladas são ignoradas. O agendador verifica novos agendamentos a cada 5 minutos e também às 07:00, no fuso `America/Sao_Paulo` por padrão. Os envios ficam registrados no SQLite para evitar duplicações no mesmo dia.

## Configuração do Firebase

1. Habilite Firebase Cloud Messaging e Firebase Authentication no projeto.
2. Em **Authentication → Sign-in method**, habilite o provedor **Anonymous**. O app usa uma sessão anônima Firebase para autenticar o cadastro do FID; a API nunca confia em uma `API_KEY` embutida no APK.
3. A credencial de conta de serviço gerada foi movida para `C:/Users/Lais/.firebase/agendamentos-service-account.json`, fora do repositório. O caminho já está configurado no arquivo local `.env`.
4. Instale as dependências listadas em `requirements-api.txt`. Antes de iniciar, substitua `API_KEY=SUBSTITUA_POR_UMA_CHAVE_FORTE` no arquivo `.env` local por um segredo aleatório forte. Esse segredo protege as rotas da API e é diferente da credencial Firebase.
5. Inicie o servidor API em um processo permanente, com apenas um worker, no mesmo ambiente/volume que contém `db/clinica.db`.

## Android e Flet

O app Android Firebase registrado tem o identificador `br.com.lnovais.agendamentos`, que já foi configurado como `bundle_id` em `pyproject.toml`. O arquivo `Firebase/google-services.json` também corresponde a esse identificador. Se o ID for alterado, será necessário cadastrar um novo app Android no Firebase e baixar o arquivo de configuração correspondente.

O serviço Flutter local em `extensions/flet_firebase_messaging` implementa Firebase Messaging, solicita a permissão Android e cria uma sessão anônima do Firebase. Para executar o app durante o desenvolvimento, instale a extensão no ambiente virtual, a partir desta pasta, com `pip install -e extensions/flet_firebase_messaging`. O build Flet utiliza o caminho configurado em `pyproject.toml`. Como a extensão inclui código Dart nativo, teste-a com `flet debug android -d <device-id>` ou compile o APK com `flet build apk`; o cliente padrão de `flet run` não inclui a extensão. No desktop, a interface funciona, mas o recurso de notificações fica desativado.

Ao pressionar **Ativar notificações**, informe no campo do app a URL HTTPS pública da API. O app cadastra o Firebase Installation ID (FID) e o renova no servidor quando o Firebase emitir um novo registro. Antes disso, habilite o provedor Anonymous em Firebase Authentication.

O arquivo `Firebase/google-services.json` contém configuração pública do cliente Android e corresponde ao ID `br.com.lnovais.agendamentos`. Ele é lido como recurso do app e não contém a credencial de conta de serviço. Nunca copie `agendamentos-service-account.json` nem o `.env` para o APK. O SDK pede permissão de notificação em tempo de execução no Android 13+.

Para criar e instalar o APK no Windows, instale Android Studio com Android SDK, Platform Tools e Command-line Tools, além do JDK 17. Depois, na pasta do app, execute `flet build apk`; o Flet baixa Flutter se necessário. O SDK Android ainda precisa estar instalado e configurado. No ambiente verificado, Flutter e variáveis `ANDROID_HOME`/`ANDROID_SDK_ROOT` não foram encontrados, então o build não foi validado neste workspace.

Firebase Authentication deve ter o provedor Anonymous habilitado antes de testar. O registro anônimo só autoriza a rota de cadastro do FID; a rota de disparo manual continua protegida pela `API_KEY`. Para distribuir publicamente, considere ativar Firebase App Check e/ou substituir o acesso anônimo por login da equipe.

Exemplo de inicialização: `uvicorn api:app --host 0.0.0.0 --port 8000`. A documentação interativa ficará disponível em `/docs`.

## Endpoints

- `GET /health`: verifica se a API está disponível.
- `POST /devices`: registra ou atualiza um Firebase Installation ID (FID). O app envia `Authorization: Bearer <Firebase ID token>` e JSON com `fid` e, opcionalmente, `nome`. Para administração/testes também aceita `X-API-Key`.
- `POST /notifications/send-today`: dispara manualmente as notificações ainda não enviadas hoje; requer `X-API-Key`.

O servidor exige `API_KEY` para disparos manuais e tarefas administrativas. O app não recebe essa chave: o endpoint de dispositivo valida o ID token do Firebase Auth e aceita somente sessões anônimas. Não coloque a credencial de serviço do Firebase no app mobile. Use HTTPS e considere Firebase App Check antes de disponibilizar o app publicamente.

As notificações não exibem o nome do paciente na tela bloqueada, por privacidade. Cada push inclui `consulta_id` e data. Com o app em segundo plano, o Android mostra a notificação; em primeiro plano, o app informa a chegada na área de status. O toque abre o app, mas ainda não navega automaticamente para a consulta. O servidor e o APK precisam estar conectados à mesma base de dados de agendamentos usada pela clínica.

O agendador roda dentro do processo da API. Se o processo estiver parado, notificações ficam pendentes até o serviço voltar, quando serão enviadas na próxima verificação. Mantenha o serviço online e não execute mais de uma instância/worker do agendador com o mesmo banco.
