class GzSim9 < Formula
  desc "Gazebo Sim robot simulator"
  homepage "https://github.com/gazebosim/gz-sim"
  url "https://osrf-distributions.s3.amazonaws.com/gz-sim/releases/gz-sim-9.7.0.tar.bz2"
  sha256 "c485e7efc014f6cab89e2f6689bc716653d946a3bbdc9ac911917814c68e9bd5"
  license "Apache-2.0"

  bottle do
    root_url "https://osrf-distributions.s3.amazonaws.com/bottles-simulation"
    sha256 arm64_tahoe:   "22ee40a9cf0241c9f03ef0dc22a950c3ba2448ff3acfc3a9413e64e3fd59378f"
    sha256 arm64_sequoia: "54ec4cce1a65d8858adc2a4e27d686b8276cad30a9c3c876483987e686f953b3"
  end

  # head "https://github.com/gazebosim/gz-sim.git", branch: "gz-sim9"

  deprecate! date: "2026-12-15", because: :deprecated_upstream
  disable! date: "2027-01-25", because: :deprecated_upstream

  depends_on "cmake" => :build
  depends_on "pybind11" => :build
  depends_on "abseil"
  depends_on "ffmpeg"
  depends_on "fmt"
  depends_on "gflags"
  depends_on "google-benchmark"
  depends_on "gz-cmake4"
  depends_on "gz-common6"
  depends_on "gz-fuel-tools10"
  depends_on "gz-gui9"
  depends_on "gz-math8"
  depends_on "gz-msgs11"
  depends_on "gz-physics8"
  depends_on "gz-plugin3"
  depends_on "gz-rendering9"
  depends_on "gz-sensors9"
  depends_on "gz-tools2"
  depends_on "gz-transport14"
  depends_on "gz-utils3"
  depends_on "pkgconf"
  depends_on "protobuf"
  depends_on "python@3.15"
  depends_on "qt@5"
  depends_on "ruby"
  depends_on "sdformat15"
  depends_on "spdlog"
  depends_on "tinyxml2"

  def pythons
    deps.map(&:to_formula)
        .select { |f| f.name.match?(/^python@3\.\d+$/) }
  end

  def python_cmake_arg(python = Formula["python@3.15"])
    "-DPython3_EXECUTABLE=#{python.opt_libexec}/bin/python"
  end

  def install
    rpaths = [
      rpath,
      rpath(source: lib/"gz-sim-9/plugins", target: lib),
      rpath(source: lib/"gz-sim-9/plugins/gui", target: lib),
      rpath(source: lib/"gz-sim-9/plugins/gui/GzSim", target: lib),
      rpath(source: libexec/"gz/sim9", target: lib),
    ]
    cmake_args = std_cmake_args
    cmake_args << "-DBUILD_TESTING=OFF"
    cmake_args << "-DCMAKE_INSTALL_RPATH=#{rpaths.join(";")}"
    cmake_args << "-DPython3_EXECUTABLE=#{formula_opt_libexec("python@3.15")}/bin/python"

    mkdir "build" do
      system "cmake", "-S", "..", "-B", ".", *cmake_args
      system "make", "install"
    end

    # install to site-packages of first python version in dependency list
    python = pythons.first
    # remove @ from formula name
    python_name = python.name.tr("@", "")
    (lib/"#{python_name}/site-packages").install Dir[lib/"python/*"]
    rmdir prefix/"lib/python"
  end

  test do
    require "system_command"
    extend SystemCommand::Mixin

    # test some plugins in subfolders
    plugin_info = lambda { |p|
      # Use gz-plugin --info command to check plugin linking
      cmd = formula_opt_libexec("gz-plugin3")/"gz/plugin3/gz-plugin"
      args = ["--info", "--plugin"] << p
      # print command and check return code
      system cmd, *args
      # check that library was loaded properly
      _, stderr = system_command(cmd, args:)
      error_string = "Error while loading the library"
      assert stderr.exclude?(error_string), error_string
    }
    %w[altimeter log physics sensors].each do |system|
      plugin_info.call lib/"gz-sim-9/plugins/libgz-sim-#{system}-system.dylib"
    end
    ["libAlignTool", "libEntityContextMenuPlugin", "libGzSceneManager", "GzSim/libEntityContextMenu"].each do |p|
      plugin_info.call lib/"gz-sim-9/plugins/gui/#{p}.dylib"
    end
    # test gz sim CLI tool
    ENV["GZ_CONFIG_PATH"] = "#{opt_share}/gz"
    system formula_opt_bin("gz-tools2")/"gz",
           "sim", "-s", "--iterations", "5", "-r", "-v", "4"
    # build against API
    (testpath/"test.cpp").write <<-EOS
    #include <cstdint>
    #include <gz/sim/Entity.hh>
    #include <gz/sim/EntityComponentManager.hh>
    #include <gz/sim/components/World.hh>
    #include <gz/sim/components/Name.hh>

    using namespace gz;
    using namespace sim;

    //////////////////////////////////////////////////
    int main(int argc, char **argv)
    {
      // Warm start. Initial allocation of resources can throw off calculations.
      {
        // Create the entity component manager
        EntityComponentManager mgr;

        // Create the matching entities
        for (int i = 0; i < 100; ++i)
        {
          Entity entity = mgr.CreateEntity();
          mgr.CreateComponent(entity, components::World());
          mgr.CreateComponent(entity, components::Name("world_name"));
        }

        mgr.Each<components::World, components::Name>(
            [&](const Entity &, const components::World *,
              const components::Name *)->bool {return true;});
      }

      return 0;
    }
    EOS
    (testpath/"CMakeLists.txt").write <<-EOS
      cmake_minimum_required(VERSION 3.22.1 FATAL_ERROR)
      find_package(gz-sim9 QUIET REQUIRED)
      add_executable(test_cmake test.cpp)
      target_link_libraries(test_cmake gz-sim9::core)
    EOS
    # ENV.append_path "PKG_CONFIG_PATH", formula_opt_lib("qt@5")/"pkgconfig"
    # system "pkg-config", "--cflags", "gz-sim9"
    # cflags   = `pkg-config --cflags gz-sim9`.split
    # ldflags  = `pkg-config --libs gz-sim9`.split
    # system ENV.cc, "test.cpp",
    #                *cflags,
    #                *ldflags,
    #                "-lc++",
    #                "-o", "test"
    # system "./test"
    # test building with cmake
    ENV.append_path "CMAKE_PREFIX_PATH", formula_opt_prefix("qt@5")
    mkdir "build" do
      system "cmake", "-S", "..", "-B", "."
      system "make"
      system "./test_cmake"
    end
    # check for Xcode frameworks in bottle
    cmd_not_grep_xcode = "! grep -rnI 'Applications[/]Xcode' #{prefix}"
    system cmd_not_grep_xcode
    # check python import for first python in dependency list
    [pythons.first].each do |python|
      system python.opt_libexec/"bin/python", "-c", "import gz.sim9"
    end
    system formula_opt_libexec("python3")/"bin/python", "-c", "import gz.sim9"
  end
end
