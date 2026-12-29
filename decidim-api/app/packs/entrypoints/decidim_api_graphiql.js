import "entrypoints/decidim_api_graphiql.scss";
// Styles from node_modules/graphiql/graphiql.css
// It needs to be done in JS because postcss-import does not find files in node_modules/
// eslint-disable-next-line import/no-unresolved
import "graphiql/style.css";

import React from "react";
import { createRoot } from "react-dom/client";

import { GraphiQL } from "graphiql";
import Configuration from "src/decidim/refactor/implementation/configuration"

window.Decidim = window.Decidim || {};
window.Decidim.config = new Configuration();

window.MonacoEnvironment = {
  getWorker(_workerId, label) {
    const endpoints = window.Decidim.config.get("worker_url");
    const workerUrl = endpoints[label] || endpoints.editor;

    return new Worker(workerUrl);
  }
};

let parameters = {};

// Parse the search string to get url parameters.
const search = window.location.search;
search.
  substr(1).
  split("&").
  forEach(function (entry) {
    let eq = entry.indexOf("=");
    if (eq >= 0) {
      parameters[decodeURIComponent(entry.slice(0, eq))] = decodeURIComponent(
        entry.slice(eq + 1)
      );
    }
  });
// if variables was provided, try to format it.
if (parameters.variables) {
  try {
    parameters.variables = JSON.stringify(
      JSON.parse(parameters.variables),
      null,
      2
    );
    // eslint-disable-next-line no-unused-vars
  } catch (error) {
    // Do nothing, we want to display the invalid JSON as a string, rather
    // than present an error.
  }
}

const updateURL = function () {
  const newSearch = Object.keys(parameters).
    map(function (key) {
      return `${encodeURIComponent(
        key
      )}=${encodeURIComponent(parameters[key])}`;
    }).
    join("&");

  history.replaceState(null, null, `?${newSearch}`);
};

// When the query and variables string is edited, update the URL bar so
// that it can be easily shared
const onEditQuery = function (newQuery) {
  parameters.query = newQuery;
  updateURL();
};

const onEditVariables = function (newVariables) {
  parameters.variables = newVariables;
  updateURL();
};

// Defines a GraphQL fetcher using the fetch API.
const graphQLFetcher = function (graphQLParams) {
  const graphQLEndpoint = window.Decidim.config.get("graphql_endpoint");
  return fetch(graphQLEndpoint, {
    method: "post",
    headers: JSON.parse(window.Decidim.config.get("request_headers")),
    body: JSON.stringify(graphQLParams),
    credentials: "include"
  }).then(function (response) {
    return response.text().then(function (text) {
      try {
        return JSON.parse(text);
      } catch {
        return {
          status: response.status,
          message:
            "The server responded with invalid JSON, this is probably a server-side error",
          response: text
        };
      }
    });
  });
};

// We do not have turbo or decidim_core when this file is loaded, and we need to leave it with old "DOMContentLoaded"
window.addEventListener("DOMContentLoaded", () => {
  const container = document.getElementById("graphiql-container");

  const root = createRoot(container);

  root.render(
    React.createElement(GraphiQL, {
      fetcher: graphQLFetcher,
      defaultQuery: window.Decidim.config.get("default_query"),
      query: parameters.query,
      variables: parameters.variables,
      onEditQuery: onEditQuery,
      onEditVariables: onEditVariables
    })
  );
});
