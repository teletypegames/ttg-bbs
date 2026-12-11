# The image of TTG BBS: Ruby, the gems, ttg-common and the supervisor (bbs.rb). The boards'
# code is not in it: the stack's boards/ is mounted read-only on /app/boards, so a deploy that
# changes only a board leaves the image (and the container) as it is, and the supervisor
# restarts that board alone (Rubbs::MultiRunner, boards/.revision).
# The rule book of Warp Junction (its tools/wj, at a pinned commit): the Warp Junction board makes
# the daily maps and checks the games' replays with it.
FROM golang:1.24-alpine AS wj
ARG WARP_JUNCTION_REF=5d317569922e6aa686330179e7f4777c0eccd3d5
RUN apk add --no-cache git \
 && git clone https://git.teletypegames.org/games/warp-junction.git /src \
 && git -C /src checkout "$WARP_JUNCTION_REF" \
 && cd /src/tools/wj && CGO_ENABLED=0 go build -trimpath -o /wj .

FROM ruby:4.0-alpine

RUN apk add --no-cache git build-base tzdata rsync imagemagick imagemagick-jpeg

WORKDIR /app

ENV BUNDLE_WITHOUT=development \
    BBS_LOG_FORMAT=json \
    BBS_SHUTDOWN_SECONDS=20 \
    BBS_STATE_DIR=/app/state

COPY Gemfile Gemfile.lock ./
COPY boards/common/ttg-common.gemspec boards/common/
COPY boards/common/lib boards/common/lib
RUN bundle install

COPY --from=wj /wj /usr/local/bin/wj
COPY bbs.rb boards.yml ./
COPY bin bin
RUN mkdir -p state && chown 1000:1000 state

USER 1000:1000

EXPOSE 2323-2339 2399

LABEL org.teletypegames.autoheal=true

HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --start-interval=3s --retries=3 CMD ["bin/health"]

ENTRYPOINT ["bundle", "exec"]
CMD ["ruby", "bbs.rb"]
