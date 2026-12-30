{
  description = "Screed is a minimal frontend for the foundation mining-pool software suite.";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-22.05";

    # mk-node is a thin wrapper around node2nix
    # for some reason i couldn't get this to build using node2nix directly,
    # but it builds using mk-node.
    mk-node.url = "github:sephii/mk-node";

    # TODO: add flake utils system attrset for multiple arch support
    flake-utils.url = "github:numtide/flake-utils";

  };

  outputs = { self, nixpkgs, mk-node, flake-utils }:
    # flake-utils.lib.eachDefaultSystem (system:
    flake-utils.lib.eachSystem [ "x86_64-linux" "aarch64-linux" ] (system:
      let

        screed_overlay = (final: prev: { inherit screed; });
        pkgs = import nixpkgs {
          inherit system;
          overlays = [ mk-node.overlay screed_overlay ];
        };

        name = "screed";
        nodejs = pkgs.nodejs-16_x;
        nodeModules = pkgs.mkNodeModules { src = ./.; inherit nodejs; };

        screed = {
          static = pkgs.stdenv.mkDerivation {
            inherit name;
            src = ./.;
            buildPhase = ''
              rm -rf ./node_modules
              ln -s ${nodeModules}/lib/node_modules ./node_modules
              export PATH="${nodeModules}/bin:$PATH"
              ${nodejs}/bin/npm run build
              ls -la
            '';
            installPhase = ''
              mkdir $out;
              cp -r build/* $out/
              ls -la
              # cp -r static $out/
            '';
          };

          ## Docker image
          #    nix build '.#image'
          #    The resulting image can be loaded directly:
          #      docker load < result
          #    And executed:
          #      docker run -d --rm -p 5000:5000 screed
          container = pkgs.dockerTools.buildLayeredImage {
            inherit name;
            tag = "latest";
            # The closure of config is automatically included in the closure of
            # the final image, so no need to explicitly set contents property.
            config = {
              Cmd = [
                # TODO: fix
                "${nodejs}/bin/node"
                "${screed}/index.js"
              ];
              ExposedPorts = { "3000/tcp" = { }; };
            };
          };

          devShell = pkgs.mkShell
            {
              buildInputs = [
                pkgs.nodejs-16_x
              ];
              shellHook = ''
                rm -rf ./node_modules
                ln -s ${nodeModules}/lib/node_modules ./node_modules
                export PATH="${nodeModules}/bin:$PATH"
                zsh
              '';
            };
        };

      in
      rec
      {
        overlays = pkgs.overlays;

        packages = flake-utils.lib.flattenTree {
          static = pkgs.screed.static;
          container = pkgs.screed.container;
        };

        # 'nix build' to build default package
        defaultPackage = pkgs.screed.static;
        # 'nix develop' to enter dev environment
        devShells.default = pkgs.screed.devShell;

      });
}

