# Hardware-accelerated graphics (Mesa). GPU-vendor specifics such as the
# NVIDIA driver belong in the host, because they depend on the machine.
#
# Options:
#   myModules.hardware.graphics.enable   Enable OpenGL/Vulkan drivers.
{ config, lib, ... }:

{
  options.myModules.hardware.graphics.enable = lib.mkEnableOption "accelerated graphics";

  config = lib.mkIf config.myModules.hardware.graphics.enable {
    hardware.graphics = {
      enable = true;
      enable32Bit = lib.mkDefault true;
    };
  };
}
