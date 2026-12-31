const path = require("path");
const miniCssExtractPlugin = require("mini-css-extract-plugin");
const { inliningCss } = require("shakapacker");

const overrideMonacoConfig = (modifyConfig) => {
  modifyConfig.plugins.push({
    apply(compiler) {
      compiler.hooks.afterEnvironment.tap("MonacoEditorConfig", () => {
        const monacoRegex = /[\\/]node_modules[\\/]monaco-editor[\\/]/;

        compiler.options.module.rules.forEach((rule) => {
          if (rule.test && rule.test.test && rule.test.test("test.css")) {
            const existingExclude = rule.exclude;
            if (existingExclude) {
              if (Array.isArray(existingExclude)) {
                rule.exclude = [...existingExclude, monacoRegex];
              } else {
                rule.exclude = [existingExclude, monacoRegex];
              }
            } else {
              rule.exclude = monacoRegex;
            }
          }
        });

        compiler.options.module.rules.push({
          test: /\.css$/i,
          include: monacoRegex,
          use: [require.resolve("style-loader"), require.resolve("css-loader")]
        });
      });

      compiler.hooks.entryOption.tap("MonacoWorkerChunkLoading", (_context, entry) => {
        const monacoWorkers = [
          "monaco_worker_editor",
          "monaco_worker_json",
          "monaco_worker_graphql"
        ];

        monacoWorkers.forEach((workerName) => {
          if (entry[workerName]) {
            entry[workerName].chunkLoading = "import-scripts";
          }
        });
      });
    }
  });

  return modifyConfig;
}

const overrideSassRule = (modifyConfig) => {
  const sassLoaderPath = path.resolve(__dirname, "loaders/decidim-sass-loader") // eslint-disable-line no-undef

  const sassRule = modifyConfig.module.rules.find(
    (rule) => rule.test && rule.test.toString() === "/\\.(scss|sass)(\\.erb)?$/i"
  );
  if (sassRule) {
    const existingLoader = sassRule.use.find((use) => {
      return (typeof use === "object") && use.loader.match(/sass-loader/);
    });
    if (existingLoader) {
      existingLoader.loader = sassLoaderPath;
    } else {
      sassRule.use.push({ loader: sassLoaderPath });
    }
  } else {
    // Add the sass rule
    let baseLoader = "style-loader";
    if (!inliningCss) {
      baseLoader = miniCssExtractPlugin.loader;
    }

    // eslint-disable-next-line no-undef
    let postCssConfig = path.resolve(__dirname, "../../../postcss.config.js");
    if (postCssConfig.includes("node_modules")) {
      // eslint-disable-next-line no-undef
      postCssConfig = path.resolve(__dirname, "../../../../postcss.config.js");
    }

    modifyConfig.module.rules.push({
      test: /\.(scss|sass)(\.erb)?$/i,
      use: [
        baseLoader,
        {
          loader: require.resolve("css-loader"),
          options: {
            sourceMap: true,
            importLoaders: 2
          }
        },
        {
          loader: "postcss-loader",
          options: {
            sourceMap: true,
            postcssOptions: {
              config: postCssConfig
            }
          }
        },
        {
          loader: sassLoaderPath
        }
      ]
    });
  }

  return modifyConfig;
}

const addExternalResources = (modifyConfig) => {
  const leafletPath = path.dirname(require.resolve("leaflet"));

  // Needed for Leaflet CSS to load its images correctly.
  // See https://github.com/Leaflet/Leaflet/issues/4849 for further info
  modifyConfig.resolve.modules.push(leafletPath);

  return modifyConfig;
}

// Since all modifiers are functions, we can use a reduce clause to apply all them
module.exports = (originalConfig) => [overrideMonacoConfig, overrideSassRule, addExternalResources].reduce((acc, modifier) => modifier(acc), originalConfig)
