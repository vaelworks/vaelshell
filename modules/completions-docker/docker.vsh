// completions-docker: Docopt completion pack for `docker`.
// Import this module (see ../README.md), then call
// register-docker-completions() (importing also auto-registers). Dynamic
// <container>/<image>/<network>/<volume> resolvers return [] when the
// docker daemon is not running.

let docker_docopt_text = <<DOC
Usage:
  docker ps [options]
  docker run [options] <image>
  docker exec [options] <container> <command>
  docker logs [options] <container>
  docker stop [options] <container>
  docker start [options] <container>
  docker rm [options] <container>
  docker rmi [options] <image>
  docker build [options] <path>
  docker pull [options] <image>
  docker push [options] <image>
  docker images [options]
  docker inspect [options] <object>
  docker compose [options]
  docker compose up [options]
  docker compose down [options]
  docker compose logs [options]
  docker compose ps [options]
  docker container [options]
  docker container ls [options]
  docker container rm <container>
  docker container start <container>
  docker container stop <container>
  docker container logs <container>
  docker container exec <container> <command>
  docker container inspect <container>
  docker image [options]
  docker image ls [options]
  docker image rm <image>
  docker image inspect <image>
  docker image build [options] <path>
  docker image pull [options] <image>
  docker network [options]
  docker network ls [options]
  docker network create <network>
  docker network rm <network>
  docker network inspect <network>
  docker volume [options]
  docker volume ls [options]
  docker volume create <volume>
  docker volume rm <volume>
  docker volume inspect <volume>
  docker volume prune [options]
  docker system [options]
  docker system df [options]
  docker system prune [options]
  docker system info [options]

Options:
  -a, --all               show all containers or images
  -d, --detach            run container in the background
  -f <fmt>, --format=<fmt> format the output
  -i, --interactive       keep STDIN open
  -t, --tty               allocate a pseudo-TTY
  -p <port>, --publish=<port> publish a container port
  -e <env>, --env=<env>   set environment variable
  -v <volume>, --volume=<volume> bind mount a volume
  --rm                    automatically remove the container when it exits
  --name=<name>           assign a name to the container
  -q, --quiet             only display numeric IDs
  --no-cache              build without using cache
  -t <tag>, --tag=<tag>   tag the image
  --link <container>      add link to another container
DOC

export fn register-docker-completions() bool {
  register-docopt-completer "docker" $docker_docopt_text --resolvers {
    "<container>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(docker ps -a --format "{{.Names}}")
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "container": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(docker ps -a --format "{{.Names}}")
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "<image>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(docker images --format "{{.Repository}}:{{.Tag}}")
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "image": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(docker images --format "{{.Repository}}:{{.Tag}}")
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "<network>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(docker network ls --format "{{.Name}}")
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "network": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(docker network ls --format "{{.Name}}")
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "<volume>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(docker volume ls --format "{{.Name}}")
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "volume": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(docker volume ls --format "{{.Name}}")
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
  }
}

register-docker-completions
