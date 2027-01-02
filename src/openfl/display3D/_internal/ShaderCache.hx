package openfl.display3D._internal;

import haxe.crypto.Md5;
import haxe.io.Bytes;
import lime.graphics.BGFXRenderContext;
import lime.graphics.bgfx.BGFXShaderType;
import lime.system.System;
import lime.utils.Log;
#if (emscripten && HXCPP_WASM_PTHREADS)
import sys.thread.Mutex;
#end
#if sys
import sys.FileSystem;
import sys.io.File;
#end

/**
 * Manage compiled shader binaries and sampler slots for faster compilation times.
 * Emscripten uses an in-memory cache so shader access never synchronously reads from browser storage.
 *
 * !!! ONLY WORKS WITH BGFX !!!
 */
class ShaderCache
{
	public static inline var CACHE_VERSION:Int = 6;

	public static var enabled:Bool = #if openfl_no_shader_cache false #else true #end;

	#if emscripten
	static final __memoryBinaryCache:Map<String, Bytes> = [];
	static final __memorySamplerCache:Map<String, Map<String, Int>> = [];
	#if HXCPP_WASM_PTHREADS
	static final __memoryCacheMutex:Mutex = new Mutex();
	#end
	#end

	@:noCompletion private static var __directory:Null<String> = null;

	#if emscripten
	@:noCompletion private static function __withMemoryCache<T>(callback:Void->T):T
	{
		#if HXCPP_WASM_PTHREADS
		__memoryCacheMutex.acquire();
		#end

		try
		{
			final result:T = callback();
			#if HXCPP_WASM_PTHREADS
			__memoryCacheMutex.release();
			#end
			return result;
		}
		catch (error:Dynamic)
		{
			#if HXCPP_WASM_PTHREADS
			__memoryCacheMutex.release();
			#end
			throw error;
		}
	}
	#end

	/**
	 * Generate a special hash key for a shader stage
	 * @param bgfx The bgfx context used to build this shader
	 * @param vertexSource The original vertex shader source
	 * @param fragmentSource The original fragment shader source
	 * @param isVertex Wether the key is for the vertex stage
	 * @return a hash key `String` for this stage
	 */
	public static function getKey(bgfx:BGFXRenderContext, vertexSource:String, fragmentSource:String, isVertex:Bool):String
	{
		var renderer:Int = bgfx.getCaps().rendererType;
		return Md5.encode('2|$renderer|${isVertex ? "v" : "f"}|$vertexSource|$fragmentSource');
	}

	/**
	 * Get the compiled binary of a shader, from the disk if cached, otherwise by converting, compiling and saving it
	 * @param bgfx The bgfx context used to build this shader
	 * @param converter The converter of this shader
	 * @param vertexSource The vertex source
	 * @param fragmentSource The fragment source
	 * @param isVertex Wether to this compiles a vertex
	 * @param varyingDef The varying def for this shader from the `converter`
	 * @return the compiled shader `Bytes`, or `null` on failure
	 */
	public static function compileShader(bgfx:BGFXRenderContext, converter:ShaderCConverter, vertexSource:String, fragmentSource:String, isVertex:Bool,
			varyingDef:String):Null<Bytes>
	{
		var key = getKey(bgfx, vertexSource, fragmentSource, isVertex);
		var samplers = loadSamplers(key);
		var data = samplers != null ? load(key) : null;

		if (data != null)
		{
			for (name in samplers.keys())
				converter.samplersIDs.set(name, samplers.get(name));

			return data;
		}

		var converted = converter.convertShaderSource(isVertex ? vertexSource : fragmentSource, isVertex);
		data = bgfx.compileShaderString(isVertex ? BGFXShaderType.VERTEX : BGFXShaderType.FRAGMENT, converted, varyingDef);

		if (data != null) save(key, data, converter.samplersIDs);

		return data;
	}

	/**
	 * Compile the fragment and vertex of a shader into the cache if they aren't
	 * @param bgfx The bgfx context used to build this shader
	 * @param vertexSource The vertex source
	 * @param fragmentSource The fragment source
	 * @return `null` on success, otherwise the error message of the shader that failed
	 */
	public static function precompile(bgfx:BGFXRenderContext, vertexSource:String, fragmentSource:String):Null<String>
	{
		var converter = new ShaderCConverter();
		var varyingDef = converter.generateVaryingDef(vertexSource, fragmentSource);
		var error:Null<String> = null;

		if (compileShader(bgfx, converter, vertexSource, fragmentSource, true, varyingDef) == null)
		{
			error = 'vertex: ' + bgfx.getLastShaderMessage();
		}
		else if (compileShader(bgfx, converter, vertexSource, fragmentSource, false, varyingDef) == null)
		{
			error = 'fragment: ' + bgfx.getLastShaderMessage();
		}

		converter.dispose();

		return error;
	}

	/**
	 * Check if a compiled shader and its sampler slots are cached
	 * @param key The hash key for this shader
	 * @return `true` if both the shader binary and its sampler slots exist in the cache, otherwise `false`
	 */
	public static function exists(key:String):Bool
	{
		#if sys
		if (!enabled) return false;

		#if emscripten
		return __withMemoryCache(() -> __memoryBinaryCache.exists(key) && __memorySamplerCache.exists(key));
		#else
		var path = getCachePath(key);
		var samplersPath = getCachePath(key, "samplers");
		if (path == null || samplersPath == null) return false;

		try
		{
			return FileSystem.exists(path) && FileSystem.exists(samplersPath);
		}
		catch (e:Dynamic)
		{
			return false;
		}
		#end
		#else
		return false;
		#end
	}

	/**
	 * Load compiled shader bytes from the cache
	 * @param key The hash key for this shader
	 * @return the compiled shader `Bytes` if a shader is found on the disk, otherwise `null`
	 */
	public static function load(key:String):Null<Bytes>
	{
		#if sys
		if (!enabled) return null;

		#if emscripten
		final cached:Null<Bytes> = __withMemoryCache(() -> __memoryBinaryCache.get(key));
		if (cached == null || cached.length < 4) return null;

		final magic:String = cached.getString(0, 3);
		if (magic != "VSH" && magic != "FSH" && magic != "CSH") return null;

		final copy:Bytes = Bytes.alloc(cached.length);
		copy.blit(0, cached, 0, cached.length);
		return copy;
		#else
		var path = getCachePath(key);
		if (path == null) return null;

		try
		{
			if (!FileSystem.exists(path)) return null;

			var bytes = File.getBytes(path);

			if (bytes == null || bytes.length < 4) return null;

			var magic = bytes.getString(0, 3);
			if (magic != "VSH" && magic != "FSH" && magic != "CSH") return null;

			return bytes;
		}
		catch (e:Dynamic)
		{
			return null;
		}
		#end
		#else
		return null;
		#end
	}

	/**
	 * Load the sampler slots of a compiled shader from the cache
	 * @param key The hash key for this shader
	 * @return a `Map` of sampler names to slots if found on the disk, otherwise `null`
	 */
	public static function loadSamplers(key:String):Null<Map<String, Int>>
	{
		#if sys
		if (!enabled) return null;

		#if emscripten
		final cached:Null<Map<String, Int>> = __withMemoryCache(() -> __memorySamplerCache.get(key));
		if (cached == null) return null;

		final copy:Map<String, Int> = [];
		for (name => slot in cached)
			copy.set(name, slot);
		return copy;
		#else
		var path = getCachePath(key, "samplers");
		if (path == null) return null;

		try
		{
			if (!FileSystem.exists(path)) return null;

			var samplers = new Map<String, Int>();

			for (line in File.getContent(path).split("\n"))
			{
				var parts = line.split(" ");
				if (parts.length != 2) continue;

				var slot:Null<Int> = Std.parseInt(parts[1]);
				if (slot == null) return null;

				samplers.set(parts[0], slot);
			}

			return samplers;
		}
		catch (e:Dynamic)
		{
			return null;
		}
		#end
		#else
		return null;
		#end
	}

	public static function save(key:String, bytes:Bytes, samplers:Map<String, Int>):Void
	{
		#if sys
		if (!enabled || bytes == null || bytes.length == 0) return;

		#if emscripten
		final bytesCopy:Bytes = Bytes.alloc(bytes.length);
		bytesCopy.blit(0, bytes, 0, bytes.length);
		final samplersCopy:Map<String, Int> = [];
		for (name => slot in samplers)
			samplersCopy.set(name, slot);

		__withMemoryCache(() ->
		{
			__memorySamplerCache.set(key, samplersCopy);
			__memoryBinaryCache.set(key, bytesCopy);
			return true;
		});
		#else
		var path = getCachePath(key);
		var samplersPath = getCachePath(key, "samplers");
		if (path == null || samplersPath == null) return;

		try
		{
			// Written beside and moved into place, as a shader can be compiled on another thread while it is read here.
			// The binary goes last, since a shader only counts as cached once both files are there
			__saveAtomic(samplersPath, Bytes.ofString([for (name in samplers.keys()) '$name ${samplers.get(name)}'].join("\n")));
			__saveAtomic(path, bytes);
		}
		catch (e:Dynamic)
		{
			Log.warn('Could not write shader cache to $path: $e');
		}
		#end
		#end
	}

	#if sys
	@:noCompletion private static function __saveAtomic(path:String, bytes:Bytes):Void
	{
		var temporary = path + "." + StringTools.hex(Std.random(0x7FFFFFFF)) + ".tmp";
		File.saveBytes(temporary, bytes);

		try
		{
			FileSystem.rename(temporary, path);
		}
		catch (e:Dynamic)
		{
			// Windows does not move a file over another, and another thread may have just written the same one
			try
			{
				if (FileSystem.exists(path)) FileSystem.deleteFile(path);
				FileSystem.rename(temporary, path);
			}
			catch (e:Dynamic)
			{
				try FileSystem.deleteFile(temporary) catch (e:Dynamic) {}
				if (!FileSystem.exists(path)) throw e;
			}
		}
	}
	#end

	public static dynamic function getCachePath(key:String, extension:String = "bin"):Null<String>
	{
		#if sys
		if (__directory == null)
		{
			try
			{
				var root = System.applicationStorageDirectory;

				if (root != null)
				{
					var cacheRoot = haxe.io.Path.join([root, "shader-cache"]);
					var directory = haxe.io.Path.join([cacheRoot, 'v$CACHE_VERSION']);
					FileSystem.createDirectory(directory);
					__directory = directory;
				}
			}
			catch (e:Dynamic)
			{
				Log.warn('Could not open shader cache directory: $e');
				__directory = null;
				return null;
			}
		}

		if (__directory == null) return null;

		return haxe.io.Path.join([__directory, '$key.$extension']);
		#else
		return null;
		#end
	}
}
