# WPlan

App de planejamento financeiro do casal: caixinhas conjuntas e individuais, metas (viagem, casamento, casa, carro, reserva e livre) com benchs e previsão de custos, frequência de guardo, projeções e lembrete no dia do salário. Design system da WPlan (temas Off-white, Preto e Azul).

## Estrutura

- `www/`: o app (HTML, CSS e JS em um arquivo, sem build) e as fontes locais em `www/fonts/`.
- `mockup/`: cópia usada para prototipar no navegador.
- `android/`: projeto Android gerado pelo Capacitor (`com.wplan.app`).
- Os dados ficam no `localStorage` do aparelho. Ainda não há servidor: convites e avisos entre o casal são simulados.

## Rodar no navegador

```bash
npx serve www
```

## Gerar o APK

Requisitos: Node 22, Java 21 e Android SDK (plataforma 36).

```bash
npm install
npx cap sync android
cd android && ./gradlew assembleDebug
```

O APK sai em `android/app/build/outputs/apk/debug/app-debug.apk` (assinado com a chave de debug, bom para instalar direto no celular). Para publicar na Play Store é preciso gerar um build `release` assinado com uma chave própria.

## Banco de dados (Supabase)

O app guarda tudo no Supabase (Postgres + login + realtime). Sem configurar, ele roda em modo local (só no aparelho, com dados de exemplo).

1. Crie um projeto em https://supabase.com.
2. No **SQL Editor**, rode o conteúdo de `supabase/migrations/0001_wplan.sql`.
3. Em **Authentication > Providers > Email**, desligue "Confirm email" (assim o cadastro entra direto).
4. Em **Project Settings > API**, copie a **Project URL** e a **anon public key** para `www/config.js`:
   ```js
   window.WPLAN_CONFIG = { url: 'https://xxxx.supabase.co', anonKey: 'eyJ...' };
   ```
   A anon key é pública por desenho. Quem protege os dados são as regras RLS do SQL. Nunca use a `service_role` aqui.
5. Gere o APK de novo (`npx cap sync android` e `cd android && ./gradlew assembleDebug`).

Como funciona: cada pessoa cria conta (e-mail e senha) e ganha um código `WP-XXXX`. Conexões são pedidos aceitos pela outra pessoa. Convites de caixinha ficam pendentes até serem aceitos. Só quem participa da caixinha vê os guardos, os pulos e a meta ligada a ela. Apelidos são privados.
Fotos de capa e de benchmarks ainda ficam dentro da meta (base64). Mover para o Supabase Storage é um próximo passo.
