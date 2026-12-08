// Der Loader hält Exporte pro Player-Instanz. Zirkuläre UI-Verweise dürfen
// Exporte erst im Ereignishandler lesen, wenn alle Module initialisiert sind.
function webModuleLoader(factories, dependencies) {
  const loaded = new Map(Object.entries(dependencies));
  function require(name) {
    if (loaded.has(name)) return loaded.get(name);
    if (!Object.prototype.hasOwnProperty.call(factories, name)) {
      throw new Error(`Unknown web module: ${name}`);
    }
    const exports = {};
    loaded.set(name, exports);
    factories[name](require, exports);
    return exports;
  }
  return require;
}
