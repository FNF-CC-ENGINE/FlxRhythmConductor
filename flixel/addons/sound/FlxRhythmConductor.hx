package flixel.addons.sound;

import flixel.FlxG;
import flixel.addons.sound.FlxRhythmConductorConstants as Constants;
import flixel.addons.sound.FlxRhythmConductorUtil;
import flixel.addons.sound.FlxTimeSignature;
import flixel.addons.sound.MusicTimeChangeEvent;
import flixel.math.FlxMath;
import flixel.sound.FlxSound;
import flixel.tweens.FlxEase;
import flixel.util.FlxSort;
import flixel.util.FlxSignal;
import flixel.util.FlxDestroyUtil.IFlxDestroyable;
import haxe.Log;

using flixel.addons.sound.FlxRhythmConductorUtil;

typedef RhythmSignal<T> = FlxTypedSignal<(time:T, backward:Bool)->Void>;

class FlxRhythmConductor implements IFlxDestroyable
{
	public static var instance(get, never):FlxRhythmConductor;

	public static var measureHit(default, null):RhythmSignal<Int> = new RhythmSignal();

	public static var beatHit(default, null):RhythmSignal<Int> = new RhythmSignal();

	public static var stepHit(default, null):RhythmSignal<Int> = new RhythmSignal();

	public static var bpmChange(default, null):FlxTypedSignal<Float->Void> = new FlxTypedSignal();

	public var onMeasureHit(default, null):RhythmSignal<Int> = new RhythmSignal();

	public var onBeatHit(default, null):RhythmSignal<Int> = new RhythmSignal();

	public var onStepHit(default, null):RhythmSignal<Int> = new RhythmSignal();

	public var onBpmChange(default, null):FlxTypedSignal<Float->Void> = new FlxTypedSignal();

	public var target(get, set):Null<FlxSound>;

	public var timeChanges:Array<MusicTimeChangeEvent> = [];
	public var currentTimeChange(default, null):Null<MusicTimeChangeEvent>;
	public var prevCurrentTimeChange(default, null):Null<MusicTimeChangeEvent>;

	public var musicPosition(get, null):Float = 0;
	public var frameMusicPosition(get, null):Float = 0;

	public var musicPositionOffset:Float = Constants.MUSIC_POSITION_OFFSET;

	public var allowInterpolateSignals:Bool = true;

	public var percent(get, set):Float;

	public var musicLength(get, never):Float;

	public var currentBpm(get, never):Float;
	public var startBpm(get, never):Float;

	public var currentMeasure(default, null):Int = 0;
	public var currentMeasureTime(default, null):Float = 0;

	public var currentBeat(default, null):Int = 0;
	public var currentBeatTime(default, null):Float = 0;

	public var currentStep(default, null):Int = 0;
	public var currentStepTime(default, null):Float = 0;

	public var measureLengthMs(get, never):Float;

	public var beatLengthMs(get, never):Float;

	public var stepLengthMs(get, never):Float;

	public var beatsPerMeasure(get, never):Float;

	public var stepsPerMeasure(get, never):Float;

	public var timeSignatureNumerator(get, never):FlxTimeSignature;

	public var timeSignatureDenominator(get, never):FlxTimeSignature;

	@:noCompletion
	static var _instance:Null<FlxRhythmConductor> = null;

	@:noCompletion
	static var _watchInstance:Null<FlxRhythmConductor> = null;

	@:noCompletion
	var _elapsed:Float = 0.0;

	@:noCompletion
	var overrideBpm:Null<Float> = null;

	// @:noCompletion var prevTimestamp:Float = 0;

	@:noCompletion
	var prevTime:Float = 0;

	@:noCompletion
	var _updateTarget:Null<FlxSound>;

	@:noCompletion
	var _target:Null<FlxSound> = null;

	/**
	 * The Contructor.
	 */
	public function new() {}

	public function connectWatch(force:Bool = false)
	{
		#if FLX_DEBUG
		if (_watchInstance == this)
			return;

		if (_watchInstance != null)
		{
			if (force)
				_watchInstance.removeWatch();
			else
				return;
		}

		_watchInstance = this;

		for (i in [
			'musicPosition',
			'frameMusicPosition',
			'currentBpm',
			'currentStepTime',
			'currentBeatTime',
			'currentMeasureTime',
			'currentStep',
			'currentBeat',
			'currentMeasure',
			'timeSignatureNumerator',
			'timeSignatureDenominator',
		])
			FlxG.watch.add(this, i, i);

		FlxG.signals.postUpdate.add(quickWatchStuff);
		#end
	}

	public function removeWatch()
	{
		#if FLX_DEBUG
		if (_watchInstance == this)
			_watchInstance = null;

		for (i in [
			'musicPosition',
			'frameMusicPosition',
			'currentBpm',
			'currentStepTime',
			'currentBeatTime',
			'currentMeasureTime',
			'currentStep',
			'currentBeat',
			'currentMeasure',
			'timeSignatureNumerator',
			'timeSignatureDenominator',
		])
			@:nullSafety(Off) FlxG.watch.remove(this, i);

		FlxG.signals.postUpdate.remove(quickWatchStuff);
		#end
	}

	public function destroy():Void
	{
		timeChanges = [];

		removeWatch();
	}

	public static function reset():Void
	{
		if (FlxRhythmConductor._instance != null)
			FlxRhythmConductor._instance.destroy();

		set_instance(new FlxRhythmConductor());
	}

	public function update(?musicPos:Float) // TODO: Avoid constantly using iterations
	{
		_updateTarget = target;

		var oldMeasure:Int = this.currentMeasure;
		var oldBeat:Int = this.currentBeat;
		var oldStep:Int = this.currentStep;
		var oldBpm:Float = this.currentBpm;

		if (_updateTarget == null && musicPos == null)
		{
			_elapsed = FlxG.elapsed * Constants.MS_PER_SECS;
			musicPosition += _elapsed;
			frameMusicPosition += _elapsed;
		}
		else
		{
			var prevMusicPosition = musicPosition;
			var musicPosValue:Float = musicPos ?? _updateTarget?.time ?? 0;
			var frameMusicPos:Float = frameMusicPosition + FlxG.elapsed * Constants.MS_PER_SECS;
			
			final isTargetPlaying:Bool = _updateTarget?.playing ?? false;

			if (_updateTarget != null && !isTargetPlaying)
				frameMusicPos = frameMusicPosition;

			if (isTargetPlaying)
			{
				musicPosition = musicPosValue.clamp(0, musicLength);
				frameMusicPosition = frameMusicPos.clamp(0, musicLength);
			}
			else
			{
				musicPosition = musicPosValue;
				frameMusicPosition = frameMusicPos;
			}
			_elapsed = musicPosition - prevMusicPosition;
		}

		currentTimeChange = timeChanges[0];
		prevCurrentTimeChange = null;
		if (musicPosition > 0.0)
		{
			for (i in 0...timeChanges.length)
			{
				if (this.musicPosition >= timeChanges[i].time)
				{
					prevCurrentTimeChange = currentTimeChange;
					currentTimeChange = timeChanges[i];
				}

				if (this.musicPosition < timeChanges[i].time)
					break;
			}
		}

		if (_updateTarget != null && overrideBpm == null && currentTimeChange == null)
			trace("[WARNING] Unable to obtain timeChange, cancelling musicPos update.");
		else
			_updateValues();

		if (currentBpm != oldBpm)
			this.onBpmChange.dispatch(currentBpm);

		_dispatchChange(oldStep, currentStep, this.onStepHit);
		_dispatchChange(oldBeat, currentBeat, this.onBeatHit);
		_dispatchChange(oldMeasure, currentMeasure, this.onMeasureHit);

		// only update the timestamp if musicPosition actually changed
		// which it doesn't do every frame!
		if (musicPosition != prevTime)
		{
			// Update the timestamp for use in-between frames.
			frameMusicPosition = prevTime = musicPosition;
			// prevTimestamp = lime.system.System.getTimer();
		}
	}

	function _dispatchChange(oldVal:Int, currentVal:Int, dispatcher:RhythmSignal<Int>)
	{
		if (currentVal != oldVal)
		{
			if (allowInterpolateSignals && Math.abs(currentVal - oldVal) > 1.)
			{
				if (oldVal < currentVal)
				{
					var i:Int = oldVal;
					while (i < currentVal)
					{
						dispatcher.dispatch(++i, false);
					}
				}
				else
				{
					var i:Int = oldVal;
					while (i > currentVal)
					{
						dispatcher.dispatch(i--, true);
					}
				}
			}
			else
			{
				dispatcher.dispatch(currentVal, currentVal < oldVal);
			}
		}
	}

	public function getCurrentTimeChangeBPMAccurate(musicPos:Float):Float
	{
		if (currentTimeChange == null)
			return Constants.BPM;
		if (prevCurrentTimeChange != null && currentTimeChange.duration > 0 && musicPos <= currentTimeChange.endTime)
		{
			var neededBpm = FlxMath.lerp(prevCurrentTimeChange.bpm, currentTimeChange.bpm, currentTimeChange.caltEase(musicPos));
			// trace(currentTimeChange.caltEase(musicPos));
			// if (musicPos + _elapsed >= currentTimeChange.endTime)
			// 	neededBpm = currentTimeChange.bpm;

			return neededBpm;
		}
		return currentTimeChange.bpm;
	}

	public function setupTimeChanges(songTimeChanges:Array<MusicTimeChangeEvent>):Void
	{
		if (songTimeChanges.length > 0)
		{
			timeChanges = songTimeChanges.copy();
			MusicTimeChangeEvent.sortTimeChanges(timeChanges);
		}
		else
		{
			timeChanges = [];
		}

		update(musicPosition);
	}

	public function getCumulativeSteps(time:Float):Float
	{
		if (timeChanges.length == 0)
			return (time / stepLengthMs); // FlxMath.roundDecimal((time / stepLengthMs), 4);

		var totalSteps:Float = 0;
		var lastEventEndTime:Float = 0;
		var lastBpm:Float = startBpm;
		var timePassed:Float = 0;

		for (i in 0...timeChanges.length)
		{
			var event:MusicTimeChangeEvent = timeChanges[i];
			var nextEvent:Null<MusicTimeChangeEvent> = timeChanges[i + 1];
			var eventEndTime = event.time;

			if (lastEventEndTime < event.time && time > lastEventEndTime)
			{
				var segmentStart = lastEventEndTime;
				var segmentEnd = Math.min(event.time, time);
				var segmentDuration = segmentEnd - segmentStart;

				if (segmentDuration > 0)
				{
					totalSteps += segmentDuration * lastBpm.getStepsPerMs();
					timePassed += segmentDuration;
				}
			}

			if (time <= event.time)
				break;

			if (event.duration > 0)
			{
				eventEndTime += event.duration;
				var interpStart = Math.max(event.time, lastEventEndTime);
				var interpEnd = Math.min(eventEndTime, time);
				var interpDuration = interpEnd - interpStart;

				if (interpDuration > 0)
				{
					var prevBpm = (i == 0) ? startBpm : timeChanges[i - 1].bpm;

					var steps:Float = 0.0;
					// var stepsPerPart:Int = 100;
					var stepsPerPart:Int = Math.floor(interpDuration / 10);
					var partDuration:Float = interpDuration / stepsPerPart;

					for (j in 0...stepsPerPart)
					{
						var partStart = interpStart + j * partDuration;
						var currentBpm = FlxMath.lerp(prevBpm, event.bpm, event.caltEase(partStart));
						steps += partDuration * currentBpm.getStepsPerMs();
					}

					totalSteps += steps;
					timePassed += interpDuration;
				}
				lastBpm = event.bpm;
				lastEventEndTime = eventEndTime;
			}
			else
			{
				lastBpm = event.bpm;
				lastEventEndTime = event.time;
			}

			if (time > eventEndTime && (nextEvent == null || time < nextEvent.time))
			{
				var segmentStart = eventEndTime;
				var segmentEnd = (nextEvent != null ? Math.min(nextEvent.time, time) : time);
				var segmentDuration = segmentEnd - segmentStart;

				if (segmentDuration > 0)
				{
					totalSteps += segmentDuration * lastBpm.getStepsPerMs();
					timePassed += segmentDuration;
				}
				lastEventEndTime = segmentEnd;
			}

			if (time <= lastEventEndTime)
				break;
		}

		if (time > lastEventEndTime)
		{
			var segmentDuration = time - lastEventEndTime;
			totalSteps += segmentDuration * lastBpm.getStepsPerMs();
		}

		return totalSteps;
	}

	public function getCumulativeMeasures(time:Float):Float
	{
		if (timeChanges.length == 0)
			return currentBeatTime / Constants.BEATS_PER_MEASURE * FlxRhythmConductorUtil.getTimeSignatureFactor(Constants.TIME_SIGNATURE_NUM, Constants.TIME_SIGNATURE_DEN);

		var totalMeasures:Float = 0;
		var lastEventEndTime:Float = 0;
		var lastBpm:Float = startBpm;
		var lastTimeSignatureNum:FlxTimeSignature = Constants.TIME_SIGNATURE_NUM;
		var lastTimeSignatureDen:FlxTimeSignature = Constants.TIME_SIGNATURE_DEN;
		var timePassed:Float = 0;

		for (i in 0...timeChanges.length)
		{
			var event:MusicTimeChangeEvent = timeChanges[i];
			var nextEvent:Null<MusicTimeChangeEvent> = timeChanges[i + 1];
			var eventEndTime = event.time;

			if (lastEventEndTime < event.time && time > lastEventEndTime)
			{
				var segmentStart = lastEventEndTime;
				var segmentEnd = Math.min(event.time, time);
				var segmentDuration = segmentEnd - segmentStart;

				if (segmentDuration > 0)
				{
					var measureLengthMs = lastBpm.getMeasureLengthMs(lastTimeSignatureNum, lastTimeSignatureDen);
					totalMeasures += segmentDuration / measureLengthMs;
					timePassed += segmentDuration;
				}
			}

			if (time <= event.time)
				break;

			lastTimeSignatureNum = event.timeSignatureNum;
			lastTimeSignatureDen = event.timeSignatureDen;

			if (event.duration > 0)
			{
				eventEndTime += event.duration;
				var interpStart = Math.max(event.time, lastEventEndTime);
				var interpEnd = Math.min(eventEndTime, time);
				var interpDuration = interpEnd - interpStart;

				if (interpDuration > 0)
				{
					var prevBpm = (i == 0) ? startBpm : timeChanges[i - 1].bpm;
					// var stepsPerPart = 100;
					var stepsPerPart:Int = Math.floor(interpDuration / 10);
					var partDuration = interpDuration / stepsPerPart;

					for (j in 0...stepsPerPart)
					{
						var partStart = interpStart + j * partDuration;
						var currentBpm = FlxMath.lerp(prevBpm, event.bpm, event.caltEase(partStart));

						var measureLengthMs = currentBpm.getMeasureLengthMs(lastTimeSignatureNum, lastTimeSignatureDen);
						totalMeasures += partDuration / measureLengthMs;
					}
					timePassed += interpDuration;
				}
				lastBpm = event.bpm;
				lastEventEndTime = eventEndTime;
			}
			else
			{
				lastBpm = event.bpm;
				lastEventEndTime = event.time;
			}

			if (time > lastEventEndTime && (nextEvent == null || time < nextEvent.time))
			{
				var segmentStart = lastEventEndTime;
				var segmentEnd = (nextEvent != null ? Math.min(nextEvent.time, time) : time);
				var segmentDuration = segmentEnd - segmentStart;

				if (segmentDuration > 0)
				{
					var measureLengthMs = lastBpm.getMeasureLengthMs(lastTimeSignatureNum, lastTimeSignatureDen);
					totalMeasures += segmentDuration / measureLengthMs;
					timePassed += segmentDuration;
				}
				lastEventEndTime = segmentEnd;
			}

			if (time <= lastEventEndTime)
				break;
		}

		if (time > lastEventEndTime)
		{
			var segmentDuration = time - lastEventEndTime;
			var measureLengthMs = lastBpm.getMeasureLengthMs(lastTimeSignatureNum, lastTimeSignatureDen);
			totalMeasures += segmentDuration / measureLengthMs;
		}

		return totalMeasures;
	}

	function _updateValues()
	{
		currentStepTime = getCumulativeSteps(musicPosition);
		currentBeatTime = currentStepTime / Constants.STEPS_PER_BEAT;
		currentMeasureTime = getCumulativeMeasures(musicPosition);

		currentStep = Math.floor(currentStepTime);
		currentBeat = Math.floor(currentBeatTime);
		currentMeasure = Math.floor(currentMeasureTime);
	}

	function quickWatchStuff()
	{
		FlxG.watch.addQuick("ct:time", this.currentTimeChange?.time);
		FlxG.watch.addQuick("ct:dur", this.currentTimeChange?.duration);
		FlxG.watch.addQuick("ct:etime", this.currentTimeChange?.endTime);
		// FlxG.watch.addQuick("ct:ease", this.currentTimeChange?.ease);
	}

	@:noCompletion
	function _setTargetTime(time:Float) {
		var _target:Null<FlxSound> = target;
		if (_target != null)
			_target.time = time;
	}

	@:noCompletion
	function get_musicPosition():Float
	{
		return (musicPosition + musicPositionOffset).clamp(0, musicLength);
	}

	@:noCompletion
	function get_frameMusicPosition():Float
	{
		return (frameMusicPosition + musicPositionOffset).clamp(0, musicLength);
	}

	@:noCompletion
	function set_percent(newPercent:Float):Float
	{
		final newMusicPos = musicLength * newPercent;
		_setTargetTime(newMusicPos);
		this.update(newMusicPos);
		return newPercent;
	}

	@:noCompletion
	function get_percent():Float
	{
		return musicPosition / (Math.max(1, musicLength));
	}

	@:noCompletion
	function get_musicLength():Float
	{
		var t = target;
		if (t == null)
			return Constants.MS_PER_SECS; // 1000 ms
		return t.length;
	}

	@:noCompletion
	static function get_instance():FlxRhythmConductor
	{
		if (FlxRhythmConductor._instance == null)
			set_instance(new FlxRhythmConductor());

		if (FlxRhythmConductor._instance == null)
			throw "Could not initialize FlxRhythmConductor instance!";

		return FlxRhythmConductor._instance;
	}

	@:noCompletion
	static function set_instance(newInstance:FlxRhythmConductor):Null<FlxRhythmConductor>
	{
		if (FlxRhythmConductor._instance != null)
			clearSingleton(FlxRhythmConductor._instance);

		FlxRhythmConductor._instance = newInstance;

		if (FlxRhythmConductor._instance != null)
			setupSingleton(FlxRhythmConductor._instance);

		return FlxRhythmConductor._instance;
	}

	static function setupSingleton(input:FlxRhythmConductor):Void
	{
		input.onMeasureHit.add(dispatchMeasureHit);

		input.onBeatHit.add(dispatchBeatHit);

		input.onStepHit.add(dispatchStepHit);

		input.onBpmChange.add(dispatchBpmChange);

		input.connectWatch();
	}

	static function clearSingleton(input:FlxRhythmConductor):Void
	{
		input.onMeasureHit.remove(dispatchMeasureHit);

		input.onBeatHit.remove(dispatchBeatHit);

		input.onStepHit.remove(dispatchStepHit);

		input.onBpmChange.remove(dispatchBpmChange);

		input.removeWatch();
	}

	static function dispatchMeasureHit(measure:Int, backward:Bool):Void
	{
		FlxRhythmConductor.measureHit.dispatch(measure, backward);
	}

	static function dispatchBeatHit(beat:Int, backward:Bool):Void
	{
		FlxRhythmConductor.beatHit.dispatch(beat, backward);
	}

	static function dispatchStepHit(step:Int, backward:Bool):Void
	{
		FlxRhythmConductor.stepHit.dispatch(step, backward);
	}

	static function dispatchBpmChange(bpm:Float):Void
	{
		FlxRhythmConductor.bpmChange.dispatch(bpm);
	}

	@:noCompletion
	function get_target():Null<FlxSound>
	{
		return _target ?? FlxG.sound?.music;
	}

	@:noCompletion
	inline function set_target(newTarget:Null<FlxSound>):Null<FlxSound>
	{
		return _target = newTarget;
	}

	@:noCompletion
	inline function get_measureLengthMs():Float
	{
		return currentBpm.getMeasureLengthMs(timeSignatureNumerator, timeSignatureDenominator);
	}

	@:noCompletion
	inline function get_beatLengthMs():Float
	{
		return currentBpm.getBeatLengthMs();
	}

	@:noCompletion
	inline function get_stepLengthMs():Float
	{
		return currentBpm.getStepLengthMs();
	}

	@:noCompletion
	inline function get_beatsPerMeasure():Float
	{
		return FlxRhythmConductorUtil.getBeatsPerMeasure(timeSignatureNumerator, timeSignatureDenominator);
	}

	@:noCompletion
	inline function get_stepsPerMeasure():Float
	{
		return FlxRhythmConductorUtil.getStepsPerMeasure(timeSignatureNumerator, timeSignatureDenominator);
	}

	@:noCompletion
	function get_timeSignatureNumerator():FlxTimeSignature
	{
		return currentTimeChange?.timeSignatureNum ?? Constants.TIME_SIGNATURE_NUM;
	}

	@:noCompletion
	function get_timeSignatureDenominator():FlxTimeSignature
	{
		return currentTimeChange?.timeSignatureDen ?? Constants.TIME_SIGNATURE_DEN;
	}

	@:noCompletion
	function get_currentBpm():Float
	{
		if (overrideBpm != null)
			return overrideBpm;

		return getCurrentTimeChangeBPMAccurate(musicPosition);
	}

	@:noCompletion
	function get_startBpm():Float
	{
		if (overrideBpm != null)
			return overrideBpm;

		return timeChanges[0]?.bpm ?? Constants.BPM;
	}
}
