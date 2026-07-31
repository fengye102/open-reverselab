'use strict';

function emit(event, data) {
  send(Object.assign({ event: event, timestamp: Date.now() }, data || {}));
}

emit('script_loaded', {
  pid: Process.id,
  arch: Process.arch,
  platform: Process.platform
});

function hookNativeExport(name, callbacks) {
  const address = Module.findGlobalExportByName(name);
  if (address === null) {
    emit('hook_unavailable', { hook: name, error: 'export not found' });
    return;
  }
  Interceptor.attach(address, callbacks);
  emit('hook_ready', { hook: name, address: address.toString() });
}

hookNativeExport('getaddrinfo', {
  onEnter(args) {
    this.node = args[0].isNull() ? null : args[0].readUtf8String();
    this.service = args[1].isNull() ? null : args[1].readUtf8String();
  },
  onLeave(retval) {
    emit('dns', {
      host: this.node,
      service: this.service,
      result: retval.toInt32()
    });
  }
});

const dlopenAddress = Module.findGlobalExportByName('android_dlopen_ext') ||
  Module.findGlobalExportByName('dlopen');
if (dlopenAddress !== null) {
  Interceptor.attach(dlopenAddress, {
    onEnter(args) {
      this.path = args[0].isNull() ? null : args[0].readUtf8String();
    },
    onLeave(retval) {
      emit('dlopen', { path: this.path, handle: retval.toString() });
    }
  });
  emit('hook_ready', { hook: 'dlopen', address: dlopenAddress.toString() });
}

Java.perform(function () {
  function guard(name, fn) {
    try {
      fn();
      emit('hook_ready', { hook: name });
    } catch (error) {
      emit('hook_unavailable', { hook: name, error: String(error) });
    }
  }

  guard('java.net.URL', function () {
    const URL = Java.use('java.net.URL');
    const init = URL.$init.overload('java.lang.String');
    init.implementation = function (value) {
      emit('url', { value: String(value) });
      return init.call(this, value);
    };
  });

  guard('android.webkit.WebView.loadUrl', function () {
    const WebView = Java.use('android.webkit.WebView');
    const loadUrl = WebView.loadUrl.overload('java.lang.String');
    loadUrl.implementation = function (value) {
      emit('webview_url', { value: String(value) });
      return loadUrl.call(this, value);
    };
  });

  guard('okhttp3.Request$Builder.url', function () {
    const Builder = Java.use('okhttp3.Request$Builder');
    const urlString = Builder.url.overload('java.lang.String');
    urlString.implementation = function (value) {
      emit('okhttp_url', { value: String(value) });
      return urlString.call(this, value);
    };
  });

  guard('javax.crypto.Cipher.doFinal', function () {
    const Cipher = Java.use('javax.crypto.Cipher');
    const doFinal = Cipher.doFinal.overload('[B');
    doFinal.implementation = function (input) {
      const output = doFinal.call(this, input);
      emit('cipher_do_final', {
        algorithm: String(this.getAlgorithm()),
        input_length: input ? input.length : 0,
        output_length: output ? output.length : 0
      });
      return output;
    };
  });

  guard('dalvik.system.DexClassLoader', function () {
    const DexClassLoader = Java.use('dalvik.system.DexClassLoader');
    const init = DexClassLoader.$init.overload(
      'java.lang.String',
      'java.lang.String',
      'java.lang.String',
      'java.lang.ClassLoader'
    );
    init.implementation = function (dexPath, optimizedDirectory, librarySearchPath, parent) {
      emit('dex_class_loader', {
        dex_path: String(dexPath),
        library_path: String(librarySearchPath)
      });
      return init.call(this, dexPath, optimizedDirectory, librarySearchPath, parent);
    };
  });
});
