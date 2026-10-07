# The image the load test runs against and the image that gets deployed, so
# what is measured is what ships.
#
# Two stages: one that has the toolchain and one that does not. The runtime
# image carries no compiler, no dev dependencies and no test suite, because
# every one of those is code that would be sitting next to the database
# credentials for no reason.

FROM node:22-alpine AS build
WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci

COPY tsconfig.json ./
COPY src ./src
RUN npm run build


FROM node:22-alpine AS runtime
WORKDIR /app
ENV NODE_ENV=production

COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

COPY --from=build /app/dist ./dist
# Migrations are read at boot, so they travel with the image rather than being
# a separate artefact somebody has to remember to ship alongside it.
COPY migrations ./migrations
# The wallet sign-in page (decision 0047), read at boot like the migrations.
COPY public ./public

# Never root. A process that only needs to read its own files and talk to two
# databases has no use for the ability to do anything else.
USER node

EXPOSE 8080
# Answers for the process and everything it cannot work without, so an instance
# whose database has gone away is taken out of rotation rather than left to
# fail requests.
HEALTHCHECK --interval=10s --timeout=3s --start-period=20s --retries=3 \
    CMD node -e "fetch('http://127.0.0.1:'+(process.env.API_PORT||8080)+'/ready').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"

CMD ["node", "dist/index.js"]
