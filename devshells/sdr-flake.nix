{ radioPkgs }:

radioPkgs.mkShell {
  name = "sdr-devshell";
  packages = with radioPkgs; [
    # Drivers / hardware
    rtl-sdr hackrf airspy airspyhf soapysdr uhd

    # GUI
    gqrx cubicsdr sdrpp

    # Análisis / pentesting RF
    urh inspectrum multimon-ng rtl_433 dump1090-fa

    # GNU Radio / DSP
    radioPkgs.gnuradio gnuradioPackages.osmosdr

    # Modos digitales
    fldigi direwolf wsjtx

    # GPS / satélites (gps-sdr-sim no está en nixpkgs, se cayó del shell)
    gpsd gnss-sdr gpredict

    # Audio / utilidades
    sox ffmpeg audacity pavucontrol
    nodejs yarn bun pnpm
  ];
}
