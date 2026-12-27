package app.vediosoul.plugins

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.os.SystemClock
import android.util.Base64
import android.util.Log
import org.json.JSONObject
import org.mozilla.javascript.Context as RhinoContext
import org.mozilla.javascript.RhinoException
import org.mozilla.javascript.ScriptableObject
import org.mozilla.javascript.Undefined
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ExecutionException
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

object PluginPaths {
    private fun safeId(id: String) = id.replace("/", "_").replace("\\", "_")

    fun pluginsDir(context: Context): File =
        File(context.filesDir, "plugins").apply { mkdirs() }

    fun pluginDir(context: Context, id: String): File =
        File(pluginsDir(context), safeId(id))

    fun dataDir(context: Context, id: String): File =
        File(File(context.filesDir, "plugin_data"), safeId(id)).apply { mkdirs() }

    fun cacheDir(context: Context, id: String): File =
        File(File(context.cacheDir, "plugin_cache"), safeId(id)).apply { mkdirs() }

    fun historyFile(context: Context, id: String): File =
        File(dataDir(context, id), "playback_history.json")
}

class PluginRuntime(private val context: Context) {

    fun invoke(plugin: InstalledPlugin, request: JSONObject, timeoutMs: Long): JSONObject {
        val dataDir = PluginPaths.dataDir(context, plugin.id)
        val cacheDir = PluginPaths.cacheDir(context, plugin.id)
        val bridge = JsBridge(context, plugin, dataDir, cacheDir)
        val payloadJson = request.toString()
        val executor = Executors.newSingleThreadExecutor { r ->
            Thread(r, "vs-plugin-${plugin.id}").apply { isDaemon = true }
        }
        val future = executor.submit<JSONObject> {
            evaluate(plugin, bridge, payloadJson)
        }
        return try {
            future.get(timeoutMs, TimeUnit.MILLISECONDS)
        } catch (e: TimeoutException) {
            future.cancel(true)
            throw PluginException("插件响应超时")
        } catch (e: ExecutionException) {
            val cause = e.cause
            if (cause is PluginException) throw cause
            throw PluginException(cause?.message ?: "插件执行失败")
        } catch (e: InterruptedException) {
            future.cancel(true)
            Thread.currentThread().interrupt()
            throw PluginException("插件执行被中断")
        } finally {
            executor.shutdownNow()
        }
    }

    private fun evaluate(plugin: InstalledPlugin, bridge: JsBridge, payloadJson: String): JSONObject {
        val cx = RhinoContext.enter()
        try {
            cx.optimizationLevel = -1
            cx.languageVersion = RhinoContext.VERSION_ES6
            val scope = cx.initStandardObjects()
            ScriptableObject.putProperty(scope, "__bridge", RhinoContext.javaToJS(bridge, scope))
            cx.evaluateString(scope, PRELUDE_JS, "vediosoul-prelude.js", 1, null)

            val quotedPayload = JSONObject.quote(payloadJson)
            val quotedEntry = JSONObject.quote(plugin.manifest.executable)
            val script = """
                (function() {
                  var handler = __loadEntry($quotedEntry);
                  var request = JSON.parse($quotedPayload);
                  var result = handler(request);
                  if (result === undefined || result === null) {
                    throw new Error('插件未返回数据');
                  }
                  return JSON.stringify(result);
                })()
            """.trimIndent()

            val result = cx.evaluateString(scope, script, "plugin-${plugin.id}", 1, null)
            if (result == null || result is Undefined) {
                throw PluginException("插件未返回数据")
            }
            val text = RhinoContext.toString(result).trim()
            if (text.isEmpty()) throw PluginException("插件返回数据为空")
            return try {
                JSONObject(text)
            } catch (_: Exception) {
                throw PluginException("插件返回数据格式无效")
            }
        } catch (e: RhinoException) {
            val detail = e.details()?.takeIf { it.isNotBlank() } ?: e.message
            throw PluginException(cleanJsError(detail ?: "插件执行失败"))
        } catch (e: PluginException) {
            throw e
        } catch (e: Exception) {
            throw PluginException(e.message ?: "插件执行失败")
        } finally {
            RhinoContext.exit()
        }
    }

    private fun cleanJsError(message: String): String {
        val firstLine = message.lineSequence().firstOrNull()?.trim().orEmpty()
        return firstLine.removePrefix("org.mozilla.javascript.EcmaError: ")
            .removePrefix("org.mozilla.javascript.EvaluatorException: ")
            .ifBlank { "插件执行失败" }
    }
}

class JsBridge(
    private val context: Context,
    private val plugin: InstalledPlugin,
    private val dataDir: File,
    private val cacheDir: File,
) {
    private val pluginDir: File = plugin.dir
    private val allowedRoots: List<File> = listOfNotNull(
        pluginDir,
        dataDir,
        cacheDir,
        context.filesDir,
        context.cacheDir,
        context.getExternalFilesDir(null),
    ).map { it.canonicalFile }

    fun pluginDir(): String = pluginDir.absolutePath
    fun dataDir(): String = dataDir.absolutePath
    fun cacheDir(): String = cacheDir.absolutePath

    fun resolveDataPath(relative: String): String {
        val file = File(dataDir, relative).canonicalFile
        if (file != dataDir.canonicalFile && !file.path.startsWith(dataDir.canonicalPath + File.separator)) {
            throw PluginException("路径超出插件数据目录")
        }
        return file.absolutePath
    }

    private fun resolve(raw: String): File {
        val candidate = if (raw.startsWith("/")) File(raw) else File(dataDir, raw)
        val canonical = candidate.canonicalFile
        val allowed = allowedRoots.any { root ->
            canonical == root || canonical.path.startsWith(root.path + File.separator)
        }
        if (!allowed) throw PluginException("插件只能访问应用私有目录内的文件")
        return canonical
    }

    fun isFile(path: String): Boolean = try {
        resolve(path).isFile
    } catch (_: Exception) {
        false
    }

    fun readModule(path: String): String = resolve(path).readText(Charsets.UTF_8)

    fun fsReadText(path: String): String = resolve(path).readText(Charsets.UTF_8)

    fun fsWriteText(path: String, content: String) {
        val file = resolve(path)
        file.parentFile?.mkdirs()
        file.writeText(content, Charsets.UTF_8)
    }

    fun fsAppendText(path: String, content: String) {
        val file = resolve(path)
        file.parentFile?.mkdirs()
        file.appendText(content, Charsets.UTF_8)
    }

    fun fsExists(path: String): Boolean = try {
        resolve(path).exists()
    } catch (_: Exception) {
        false
    }

    fun fsList(path: String): String {
        val dir = resolve(path)
        val arr = org.json.JSONArray()
        if (dir.isDirectory) {
            dir.listFiles()?.forEach { arr.put(it.name) }
        }
        return arr.toString()
    }

    fun fsMkdirs(path: String) {
        resolve(path).mkdirs()
    }

    fun fsRemove(path: String) {
        val file = resolve(path)
        if (file.isDirectory) file.deleteRecursively() else file.delete()
    }

    fun fsReadBase64(path: String): String =
        Base64.encodeToString(resolve(path).readBytes(), Base64.NO_WRAP)

    fun fsWriteBase64(path: String, content: String) {
        val file = resolve(path)
        file.parentFile?.mkdirs()
        file.writeBytes(Base64.decode(content, Base64.DEFAULT))
    }

    fun fsDownload(url: String, destPath: String, headersJson: String, timeoutMs: Double): String {
        val result = JSONObject()
        val dest = resolve(destPath)
        val timeout = timeoutMs.toInt().coerceIn(1000, 180000)
        val tmp = File(dest.parentFile, dest.name + ".part")
        try {
            dest.parentFile?.mkdirs()
            val conn = openConnection(url, headersJson, timeout, "GET", null, timeout)
            val status = conn.responseCode
            if (status !in 200..299) {
                result.put("ok", false).put("status", status).put("error", "HTTP $status")
                conn.disconnect()
                return result.toString()
            }
            var total = 0L
            conn.inputStream.use { input ->
                tmp.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        if (Thread.currentThread().isInterrupted) throw PluginException("下载已取消")
                        val read = input.read(buffer)
                        if (read < 0) break
                        output.write(buffer, 0, read)
                        total += read
                    }
                }
            }
            if (dest.exists()) dest.delete()
            if (!tmp.renameTo(dest)) {
                tmp.copyTo(dest, overwrite = true)
                tmp.delete()
            }
            result.put("ok", true).put("status", status).put("bytes", total).put("path", dest.absolutePath)
            conn.disconnect()
        } catch (e: Exception) {
            try { tmp.delete() } catch (_: Exception) {}
            result.put("ok", false).put("status", 0).put("error", e.message ?: "下载失败")
        }
        return result.toString()
    }

    fun httpRequest(
        method: String,
        url: String,
        headersJson: String,
        body: String?,
        timeoutMs: Double,
    ): String {
        val result = JSONObject()
        val timeout = timeoutMs.toInt().coerceIn(1000, 120000)
        try {
            val conn = openConnection(url, headersJson, timeout, method, body, timeout)
            val status = conn.responseCode
            val stream = if (status in 200..399) conn.inputStream else conn.errorStream
            val bytes = try {
                stream?.use { it.readBytes() } ?: ByteArray(0)
            } catch (_: Exception) {
                ByteArray(0)
            }
            val headers = JSONObject()
            conn.headerFields.forEach { (key, values) ->
                if (key != null && values != null) headers.put(key, values.joinToString(", "))
            }
            result.put("status", status)
            result.put("headers", headers)
            result.put("body", String(bytes, Charsets.UTF_8))
            conn.disconnect()
        } catch (e: Exception) {
            result.put("status", 0)
            result.put("error", e.message ?: "网络请求失败")
        }
        return result.toString()
    }

    private fun openConnection(
        urlString: String,
        headersJson: String,
        connectTimeout: Int,
        method: String,
        body: String?,
        readTimeout: Int,
    ): HttpURLConnection {
        val conn = URL(urlString).openConnection() as HttpURLConnection
        val verb = method.uppercase()
        conn.requestMethod = verb
        conn.connectTimeout = connectTimeout
        conn.readTimeout = readTimeout
        conn.instanceFollowRedirects = true
        var hasContentType = false
        var hasUserAgent = false
        try {
            val headers = JSONObject(headersJson)
            val keys = headers.keys()
            while (keys.hasNext()) {
                val key = keys.next()
                val value = headers.optString(key)
                if (key.equals("Content-Type", ignoreCase = true)) hasContentType = true
                if (key.equals("User-Agent", ignoreCase = true)) hasUserAgent = true
                conn.setRequestProperty(key, value)
            }
        } catch (_: Exception) {
        }
        if (!hasUserAgent) {
            conn.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 15) VedioSoul/0.3.0")
        }
        if (body != null && verb != "GET" && verb != "HEAD") {
            conn.doOutput = true
            if (!hasContentType) conn.setRequestProperty("Content-Type", "application/json; charset=utf-8")
            conn.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
        }
        return conn
    }

    fun externalDir(): String =
        context.getExternalFilesDir(null)?.absolutePath ?: dataDir.absolutePath

    fun copyToClipboard(text: String): Boolean {
        return try {
            val manager = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            manager.setPrimaryClip(ClipData.newPlainText("VedioSoul", text))
            true
        } catch (_: Exception) {
            false
        }
    }

    fun startBackgroundDownload(url: String, destPath: String, headersJson: String): String {
        val result = JSONObject()
        try {
            val dest = resolve(destPath)
            dest.parentFile?.mkdirs()
            val key = dest.absolutePath
            val existing = activeDownloads[key]
            if (existing != null && existing.isAlive) {
                result.put("ok", false).put("error", "下载已在进行中")
                return result.toString()
            }
            val stateFile = File(dest.parentFile, dest.name + ".progress.json")
            val task = DownloadTask()
            writeDownloadState(stateFile, "downloading", 0L, 0L, null)
            val thread = Thread({
                runBackgroundDownload(url, dest, stateFile, headersJson, task)
            }, "vs-download-${dest.name.take(18)}").apply { isDaemon = true }
            task.thread = thread
            activeDownloads[key] = task
            thread.start()
            result.put("ok", true).put("path", dest.absolutePath).put("statePath", stateFile.absolutePath)
        } catch (e: Exception) {
            result.put("ok", false).put("error", e.message ?: "下载启动失败")
        }
        return result.toString()
    }

    fun cancelBackgroundDownload(destPath: String): Boolean {
        return try {
            val key = resolve(destPath).absolutePath
            val task = activeDownloads[key] ?: return false
            task.cancelled = true
            try { task.connection?.disconnect() } catch (_: Exception) {
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    fun isDownloadActive(destPath: String): Boolean {
        return try {
            val key = resolve(destPath).absolutePath
            val task = activeDownloads[key]
            task != null && task.isAlive
        } catch (_: Exception) {
            false
        }
    }

    private fun runBackgroundDownload(
        url: String,
        dest: File,
        stateFile: File,
        headersJson: String,
        task: DownloadTask,
    ) {
        val part = File(dest.parentFile, dest.name + ".part")
        var conn: HttpURLConnection? = null
        try {
            if (part.exists()) part.delete()
            conn = openConnection(url, headersJson, 15_000, "GET", null, 30_000)
            task.connection = conn
            val status = conn.responseCode
            if (status !in 200..299) {
                writeDownloadState(stateFile, "error", 0L, 0L, "HTTP $status")
                return
            }
            val total = try { conn.contentLengthLong } catch (_: Exception) { -1L }.coerceAtLeast(0L)
            var written = 0L
            var lastUpdate = 0L
            conn.inputStream.use { input ->
                part.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        if (task.cancelled || Thread.currentThread().isInterrupted) {
                            throw InterruptedException("cancelled")
                        }
                        val read = input.read(buffer)
                        if (read < 0) break
                        output.write(buffer, 0, read)
                        written += read
                        val now = SystemClock.elapsedRealtime()
                        if (now - lastUpdate >= 400L) {
                            lastUpdate = now
                            writeDownloadState(stateFile, "downloading", written, total, null)
                        }
                    }
                }
            }
            if (task.cancelled) throw InterruptedException("cancelled")
            if (dest.exists()) dest.delete()
            if (!part.renameTo(dest)) {
                part.copyTo(dest, overwrite = true)
                part.delete()
            }
            writeDownloadState(stateFile, "done", written, total, null)
        } catch (e: Exception) {
            try { part.delete() } catch (_: Exception) {
            }
            if (task.cancelled) {
                writeDownloadState(stateFile, "cancelled", 0L, 0L, null)
            } else {
                writeDownloadState(stateFile, "error", 0L, 0L, e.message ?: "下载失败")
            }
        } finally {
            try { conn?.disconnect() } catch (_: Exception) {
            }
            activeDownloads.remove(dest.absolutePath, task)
        }
    }

    private fun writeDownloadState(
        stateFile: File,
        status: String,
        bytes: Long,
        total: Long,
        error: String?,
    ) {
        try {
            stateFile.parentFile?.mkdirs()
            val json = JSONObject().apply {
                put("status", status)
                put("bytes", bytes)
                put("total", total)
                if (error != null) put("error", error)
            }
            val tmp = File(stateFile.parentFile, stateFile.name + ".tmp")
            tmp.writeText(json.toString(), Charsets.UTF_8)
            if (stateFile.exists()) stateFile.delete()
            if (!tmp.renameTo(stateFile)) {
                tmp.copyTo(stateFile, overwrite = true)
                tmp.delete()
            }
        } catch (_: Exception) {
        }
    }

    fun envGet(name: String): String? = when (name) {
        "VEDIOSOUL_EXTERNAL_DIR", "EXTERNAL_DIR" -> externalDir()
        "VEDIOSOUL_PLUGIN_DIR", "PLUGIN_DIR" -> pluginDir.absolutePath
        "VEDIOSOUL_DATA_DIR", "DATA_DIR" -> dataDir.absolutePath
        "VEDIOSOUL_CACHE_DIR", "CACHE_DIR" -> cacheDir.absolutePath
        "VEDIOSOUL_PLUGIN_ID" -> plugin.id
        else -> null
    }

    fun hash(algo: String, text: String): String {
        val name = when (algo.lowercase().replace("-", "")) {
            "md5" -> "MD5"
            "sha1" -> "SHA-1"
            "sha256" -> "SHA-256"
            "sha512" -> "SHA-512"
            else -> "SHA-256"
        }
        val digest = MessageDigest.getInstance(name).digest(text.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }

    fun base64Encode(text: String): String =
        Base64.encodeToString(text.toByteArray(Charsets.UTF_8), Base64.NO_WRAP)

    fun base64Decode(text: String): String =
        String(Base64.decode(text, Base64.DEFAULT), Charsets.UTF_8)

    fun now(): Double = System.currentTimeMillis().toDouble()

    fun sleep(ms: Double) {
        try {
            Thread.sleep(ms.toLong().coerceAtLeast(0L))
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }
    }

    fun log(level: String, message: String) {
        val line = "[${plugin.id}] $message"
        when (level) {
            "error" -> Log.e("VSPlugin", line)
            "warn" -> Log.w("VSPlugin", line)
            else -> Log.d("VSPlugin", line)
        }
    }
}

class DownloadTask {
    @Volatile var cancelled: Boolean = false
    @Volatile var connection: HttpURLConnection? = null
    @Volatile var thread: Thread? = null
    val isAlive: Boolean get() = thread?.isAlive == true
}

private val activeDownloads = ConcurrentHashMap<String, DownloadTask>()

private val PRELUDE_JS = """
(function(global) {
  function stringifyArgs(args) {
    var out = [];
    for (var i = 0; i < args.length; i++) {
      var a = args[i];
      if (typeof a === 'string') out.push(a);
      else { try { out.push(JSON.stringify(a)); } catch (e) { out.push(String(a)); } }
    }
    return out.join(' ');
  }
  global.console = {
    log: function() { __bridge.log('info', stringifyArgs(arguments)); },
    warn: function() { __bridge.log('warn', stringifyArgs(arguments)); },
    error: function() { __bridge.log('error', stringifyArgs(arguments)); }
  };
  global.sleep = function(ms) { __bridge.sleep(Number(ms) || 0); };
  global.now = function() { return __bridge.now(); };
  global.env = function(name) { return __bridge.envGet(String(name)); };
  global.hash = function(algo, text) { return __bridge.hash(String(algo), String(text)); };
  global.base64Encode = function(t) { return __bridge.base64Encode(String(t)); };
  global.base64Decode = function(t) { return __bridge.base64Decode(String(t)); };
  global.PLUGIN_DIR = __bridge.pluginDir();
  global.DATA_DIR = __bridge.dataDir();
  global.CACHE_DIR = __bridge.cacheDir();
  global.EXTERNAL_DIR = __bridge.externalDir();
  global.copyText = function(text) { return __bridge.copyToClipboard(String(text)); };

  var fsApi = {
    readText: function(p) { return __bridge.fsReadText(String(p)); },
    writeText: function(p, c) { __bridge.fsWriteText(String(p), String(c)); },
    appendText: function(p, c) { __bridge.fsAppendText(String(p), String(c)); },
    exists: function(p) { return __bridge.fsExists(String(p)); },
    list: function(p) { return JSON.parse(__bridge.fsList(String(p))); },
    mkdirs: function(p) { __bridge.fsMkdirs(String(p)); },
    remove: function(p) { __bridge.fsRemove(String(p)); },
    readBase64: function(p) { return __bridge.fsReadBase64(String(p)); },
    writeBase64: function(p, b64) { __bridge.fsWriteBase64(String(p), String(b64)); },
    download: function(url, dest, opts) {
      opts = opts || {};
      return JSON.parse(__bridge.fsDownload(String(url), String(dest), JSON.stringify(opts.headers || {}), Number(opts.timeoutMs) || 120000));
    },
    downloadAsync: function(url, dest, opts) {
      opts = opts || {};
      return JSON.parse(__bridge.startBackgroundDownload(String(url), String(dest), JSON.stringify(opts.headers || {})));
    },
    cancelDownload: function(dest) { return __bridge.cancelBackgroundDownload(String(dest)); },
    isDownloadActive: function(dest) { return __bridge.isDownloadActive(String(dest)); },
    join: function() {
      var parts = [];
      for (var i = 0; i < arguments.length; i++) {
        var s = String(arguments[i]);
        if (!s) continue;
        if (s.charAt(0) === '/' && parts.length && parts[0].charAt(0) !== '/') parts = [s];
        else parts.push(s);
      }
      return parts.join('/').replace(/\/+/g, '/');
    },
    basename: function(p) { p = String(p).replace(/\/+$/, ''); var i = p.lastIndexOf('/'); return i >= 0 ? p.substring(i + 1) : p; },
    dirname: function(p) { p = String(p).replace(/\/+$/, ''); var i = p.lastIndexOf('/'); return i > 0 ? p.substring(0, i) : (p.charAt(0) === '/' ? '/' : '.'); },
    extname: function(p) { var b = fsApi.basename(String(p)); var i = b.lastIndexOf('.'); return i > 0 ? b.substring(i) : ''; },
    dataPath: function() {
      var parts = [];
      for (var i = 0; i < arguments.length; i++) parts.push(String(arguments[i]));
      return __bridge.resolveDataPath(parts.join('/'));
    }
  };
  global.fs = fsApi;

  var httpApi = {
    request: function(opts) {
      opts = opts || {};
      var headers = opts.headers || {};
      var raw = __bridge.httpRequest(
        String(opts.method || 'GET'),
        String(opts.url),
        JSON.stringify(headers),
        opts.body == null ? null : String(opts.body),
        Number(opts.timeoutMs) || 20000
      );
      var res = JSON.parse(raw);
      if (res.error) throw new Error(String(res.error));
      return res;
    },
    get: function(url, opts) {
      opts = opts || {};
      opts.url = url;
      opts.method = 'GET';
      return httpApi.request(opts);
    },
    post: function(url, body, opts) {
      opts = opts || {};
      opts.url = url;
      opts.method = 'POST';
      opts.body = body;
      return httpApi.request(opts);
    },
    getJSON: function(url, opts) {
      var res = httpApi.get(url, opts);
      if (res.status < 200 || res.status >= 300) throw new Error('HTTP ' + res.status);
      return JSON.parse(res.body);
    },
    download: function(url, dest, opts) {
      opts = opts || {};
      return fsApi.download(url, dest, opts);
    }
  };
  global.http = httpApi;

  var __modules = {};
  function normalizePath(p) {
    p = String(p).replace(/\\/g, '/');
    var parts = p.split('/');
    var out = [];
    for (var i = 0; i < parts.length; i++) {
      var s = parts[i];
      if (!s || s === '.') continue;
      if (s === '..') { if (out.length) out.pop(); continue; }
      out.push(s);
    }
    return (p.charAt(0) === '/' ? '/' : '') + out.join('/');
  }
  function dirnameOf(p) {
    p = normalizePath(p);
    var i = p.lastIndexOf('/');
    return i <= 0 ? (p.charAt(0) === '/' ? '/' : '.') : p.substring(0, i);
  }
  function builtinRequire(name) {
    if (name === 'fs' || name === 'node:fs') return fsApi;
    if (name === 'http' || name === 'node:http' || name === 'https' || name === 'node:https') return httpApi;
    if (name === 'path' || name === 'node:path') return fsApi;
    if (name === 'vediosoul' || name === 'vediosoul-sdk') {
      return { fs: fsApi, http: httpApi, env: global.env, sleep: global.sleep, hash: global.hash, log: function() { global.console.log.apply(null, arguments); } };
    }
    return null;
  }
  function requireFrom(fromDir, request) {
    request = String(request);
    var b = builtinRequire(request);
    if (b) return b;
    var base = request.charAt(0) === '/' ? normalizePath(request) : normalizePath(fromDir + '/' + request);
    var candidates = [base, base + '.js', base + '.cjs', base + '.mjs', base + '/index.js'];
    var file = null;
    for (var i = 0; i < candidates.length; i++) {
      if (__bridge.isFile(candidates[i])) { file = candidates[i]; break; }
    }
    if (!file) throw new Error('找不到模块: ' + request);
    if (__modules[file]) return __modules[file].exports;
    var module = { exports: {}, id: file };
    __modules[file] = module;
    var code = __bridge.readModule(file);
    var fn = new Function('exports', 'require', 'module', '__filename', '__dirname', code + '\n//# sourceURL=' + file);
    fn(module.exports, function(r) { return requireFrom(dirnameOf(file), r); }, module, file, dirnameOf(file));
    return module.exports;
  }
  global.__loadEntry = function(entry) {
    var file = normalizePath(PLUGIN_DIR + '/' + entry);
    if (!__bridge.isFile(file)) throw new Error('插件入口文件不存在: ' + entry);
    var lastSlash = file.lastIndexOf('/');
    var rel = './' + file.substring(lastSlash + 1);
    var exportsObj = requireFrom(dirnameOf(file), rel);
    if (typeof exportsObj === 'function') return exportsObj;
    if (exportsObj && typeof exportsObj.handle === 'function') return exportsObj.handle;
    if (exportsObj && typeof exportsObj.onRequest === 'function') return exportsObj.onRequest;
    if (exportsObj && typeof exportsObj.main === 'function') return exportsObj.main;
    if (exportsObj && typeof exportsObj.default === 'function') return exportsObj.default;
    throw new Error('插件入口需要导出处理函数（exports.handle = function(request){...} 或 module.exports = ...）');
  };
})(this);
"""
