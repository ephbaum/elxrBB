# Builds a release, then copies it into a smaller image without the source code.
FROM elixir:1.20.5-otp-29 AS build
WORKDIR /app
ENV MIX_ENV=prod
RUN mix local.hex --force && mix local.rebar --force

# Docker keeps the result of each step. As long as these files stay the same, the
# dependencies are not built again.
COPY mix.exs mix.lock ./
COPY config/config.exs config/prod.exs config/
RUN mix deps.get --only prod --check-locked && mix deps.compile

COPY config/runtime.exs config/
COPY lib lib
COPY priv priv
COPY rel rel
RUN mix release

FROM elixir:1.20.5-otp-29-slim
# The certificates that prove who a mail server or a website is.
COPY --from=build /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/
WORKDIR /app
USER nobody
ENV RELEASE_TMP=/tmp
COPY --from=build --chown=nobody /app/_build/prod/rel/elxrbb ./
HEALTHCHECK --interval=5s --start-period=30s --start-interval=1s CMD ["bash", "bin/health"]
CMD ["bin/elxrbb", "start"]
