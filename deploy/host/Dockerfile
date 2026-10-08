# The beta host (decision 0062): the service, and the game exported for Linux, which the service's
# launcher runs one instance server from for each instance.
#
# Built by deploy/compose.yaml from three places:
#   - the service, as the build's own context (services/game-api);
#   - `game`: the Linux build, exports/<version>-release/linux, made by scripts/build_client.ps1;
#   - `shared`: the repository's shared/ folder, whose schemas the service reads its items from.
#
# Debian rather than Alpine, unlike services/game-api/Dockerfile: Godot's Linux builds are linked
# against glibc, and Alpine has musl.

FROM node:22-bookworm-slim AS build
WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci

COPY tsconfig.json ./
COPY src ./src
RUN npm run build


FROM node:22-bookworm-slim AS runtime
WORKDIR /app
ENV NODE_ENV=production

COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

COPY --from=build /app/dist ./dist
# Read at boot: the migrations, the wallet sign-in page and the beta's pages, and the content the
# service keeps of its own (contracts, names, chat words).
COPY migrations ./migrations
COPY public ./public
COPY content ./content
# The item schemas, found four folders above dist/content/catalogue.js, as in a checkout.
COPY --from=shared schemas /shared/schemas

# The game, exported for Linux. Run headless by the launcher with no project folder: an exported
# build carries the game in its own pack. Godot's release builds refuse a scene named on the
# command line, so the instance server is made this copy's main scene in its override.cfg, in
# place of the one the build script wrote for players (the server's address, which an instance
# server takes from its environment instead). A release build also holds what it prints until a
# buffer fills when nobody is watching a terminal, and the launcher waits to read INSTANCE READY,
# so each line is let out as it is printed.
COPY --from=game . /opt/descent/game
RUN printf '[application]\n\nrun/main_scene="res://src/scenes/net/instance_server.tscn"\nrun/flush_stdout_on_print=true\n' \
        > /opt/descent/game/override.cfg \
    && chmod 0755 /opt/descent/game/TheDescent.x86_64 \
    && chown -R node:node /opt/descent/game
ENV INSTANCE_GODOT=/opt/descent/game/TheDescent.x86_64 \
    INSTANCE_GAME_PATH=none

# Never root. The service and the instance servers it starts only need their own files.
USER node

EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s --start-period=30s --retries=3 \
    CMD node -e "fetch('http://127.0.0.1:'+(process.env.API_PORT||8080)+'/ready').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"

CMD ["node", "dist/index.js"]
