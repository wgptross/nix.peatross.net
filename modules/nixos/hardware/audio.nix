# Audio through PipeWire, with PulseAudio and ALSA compatibility.
#
# Options:
#   myModules.hardware.audio.enable   Enable PipeWire.
{ config, lib, ... }:

{
  options.myModules.hardware.audio.enable = lib.mkEnableOption "PipeWire audio";

  config = lib.mkIf config.myModules.hardware.audio.enable {
    services.pulseaudio.enable = false;
    security.rtkit.enable = true;
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
    };
  };
}
