<p align="center"><img src="app/icon-src/millyfy.png" width="140" alt="Ícone do MillyFy"></p>

# MillyFy

Aplicativo Android para ouvir o YouTube Music: listas e paradas ao abrir, busca,
letras sincronizadas e download para ouvir offline. O login com o Google é
opcional e serve para trazer a sua biblioteca.

## Personalizar

Nome, identificador e cores ficam em [`marca.properties`](marca.properties).

## Compilar

Requisitos e detalhes em [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md). É preciso a
plataforma Android 37, o NDK 28.2.13676358, Rust com os alvos Android e `cargo-ndk`.

```bash
./gradlew :app:assembleRelease -Psquare.allAbis=true
```

A versão oficial é assinada com `millyfy-release.jks` e `keystore.properties`,
colocados na raiz do projeto. **Esses dois arquivos nunca devem ir para o
repositório.** Sem eles, o APK sai com a chave de teste e não atualiza o app já
instalado.

## Publicar uma atualização

O app procura versões novas na página *Releases* deste repositório quando é
aberto, no máximo uma vez por hora, e oferece baixar e instalar.

1. Aumente `versionCode` e `versionName` em `app/build.gradle.kts` e compile
   com a chave oficial.
2. Crie uma release com a tag `v` + versão (exemplo: `v1.3.0`), escreva as
   novidades e anexe `MillyFy-<versão>-universal.apk`.

O repositório precisa continuar público, senão os celulares não enxergam as
versões.

## Se as músicas pararem de tocar

Quase sempre o YouTube mudou algo. Traga a correção do
[projeto original](https://github.com/Lelonio/Square) ou atualize a versão do
NewPipeExtractor em `gradle/libs.versions.toml`, e compile de novo.

## Créditos e licença

Versão modificada do [Square](https://github.com/Lelonio/Square) 2.14.0, de
Lelonio, alterada em dezembro de 2026: somente YouTube Music, com nome, ícone,
cores e textos próprios.

Licença GPL-3.0-or-later, em [LICENSE](LICENSE). A tela de letras
(`LyricsView.kt`) vem do Spicy Lyrics e segue a AGPL-3.0.

Projeto não oficial, sem vínculo com o YouTube, o Google ou o Spotify, e sem
garantia de qualquer tipo.
