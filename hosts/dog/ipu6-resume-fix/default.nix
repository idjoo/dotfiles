{
  lib,
  stdenv,
  kernel,
  kernelModuleMakeFlags,
}:

stdenv.mkDerivation {
  pname = "ipu6-ljca-resume-fix";
  inherit (kernel) version;

  inherit (kernel) src;

  patches = [
    ./ljca-resume.patch
    ./ipu6-resume.patch
  ];

  nativeBuildInputs = kernel.moduleBuildDependencies;

  postPatch = ''
    printf 'obj-m := usb-ljca.o\n' > drivers/usb/misc/Kbuild
    printf 'obj-m := i2c-ljca.o\n' > drivers/i2c/busses/Kbuild
    printf 'obj-m := gpio-ljca.o\n' > drivers/gpio/Kbuild
    printf 'obj-m := spi-ljca.o\n' > drivers/spi/Kbuild
    cat > drivers/media/pci/intel/ipu6/Kbuild <<'EOF'
    obj-m := intel-ipu6.o
    intel-ipu6-y := ipu6.o ipu6-bus.o ipu6-dma.o ipu6-mmu.o ipu6-buttress.o ipu6-cpd.o ipu6-fw-com.o
    EOF
  '';

  buildPhase = ''
    runHook preBuild

    kbuild=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build
    for dir in \
      drivers/usb/misc \
      drivers/i2c/busses \
      drivers/gpio \
      drivers/spi \
      drivers/media/pci/intel/ipu6
    do
      make -C "$kbuild" \
        ${lib.escapeShellArgs kernelModuleMakeFlags} \
        KERNELRELEASE=${kernel.modDirVersion} \
        "M=$PWD/$dir" \
        modules
    done

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    kbuild=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build
    for dir in \
      drivers/usb/misc \
      drivers/i2c/busses \
      drivers/gpio \
      drivers/spi \
      drivers/media/pci/intel/ipu6
    do
      make -C "$kbuild" \
        ${lib.escapeShellArgs kernelModuleMakeFlags} \
        KERNELRELEASE=${kernel.modDirVersion} \
        "M=$PWD/$dir" \
        INSTALL_MOD_PATH="$out" \
        INSTALL_MOD_DIR=updates \
        modules_install
    done

    install -Dm644 /dev/stdin "$out/etc/depmod.d/50-ipu6-ljca-resume.conf" <<'EOF'
    override usb_ljca * updates
    override i2c_ljca * updates
    override gpio_ljca * updates
    override spi_ljca * updates
    override intel_ipu6 * updates
    EOF

    runHook postInstall
  '';

  meta = {
    description = "Patched LJCA and IPU6 modules fixing webcam resume after hibernation";
    license = lib.licenses.gpl2Only;
    platforms = lib.platforms.linux;
  };
}
