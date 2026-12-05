require "spec"
require "file_utils"
require "../../src/verisum"

private def with_path_test_directory(&)
  dir = File.tempname("verisum-path", nil)
  Dir.mkdir(dir, 0o700)
  begin
    Dir.cd(dir) { yield }
  ensure
    FileUtils.rm_r(dir)
  end
end

private def run_path_test(*args : String)
  app = Verisum::App.new
  app.stdout = stdout = IO::Memory.new
  app.stderr = stderr = IO::Memory.new
  status = app.run(["--color", "never", "-N", *args])
  {status, stdout.to_s, stderr.to_s}
end

describe "-A with native paths" do
  it "emits a usable absolute path regardless of how the input path is spelled" do
    with_path_test_directory do
      File.write("payload.txt", "")
      absolute = File.join(Dir.current, "payload.txt")
      paths = ["payload.txt", absolute]

      {% if flag?(:win32) %}
        drive, root = Path[absolute].drive_and_root
        if drive && root && drive.matches?(/\A[A-Za-z]:\z/)
          paths << "#{drive}payload.txt" # Relative to the drive's current directory.
          paths << absolute.lchop(drive) # Rooted on the current drive.
          paths << "\\\\?\\#{absolute}"  # Extended-length DOS path.
        end
      {% end %}

      paths.each do |input|
        status, output, errors = run_path_test("-c", "-a", "md5", "-A", input)
        status.should eq 0
        errors.should be_empty
        checksum, output_path = output.chomp.split("  ", 2)
        checksum.should eq "d41d8cd98f00b204e9800998ecf8427e"
        Path[output_path].absolute?.should be_true

        File.write("generated.md5", output)
        status, output, errors = run_path_test("-A", "generated.md5")
        status.should eq 0
        output.should contain "1 pass, 0 mismatches, 0 errors"
        errors.should be_empty
      end
    end
  end
end

{% if flag?(:unix) %}
  private def with_symlink_path(&)
    with_path_test_directory do
      Dir.mkdir_p("target/child")
      File.symlink("target/child", "link")
      yield
    end
  end

  describe "-A with symlinks" do
    it "hashes the same file and emits an absolute path that can be verified" do
      with_symlink_path do
        File.write("payload.txt", "different file")
        File.write("target/payload.txt", "")
        relative = "link/../payload.txt"
        absolute = File.join(Dir.current, relative)
        checksum = "d41d8cd98f00b204e9800998ecf8427e"

        run_path_test("-c", "-a", "md5", relative).should eq({0, "#{checksum}  #{relative}\n", ""})
        status, output, errors = run_path_test("-c", "-a", "md5", "-A", relative)
        {status, output, errors}.should eq({0, "#{checksum}  #{absolute}\n", ""})

        File.write("target/child/generated.md5", output)
        status, output, errors = run_path_test("target/child/generated.md5")
        status.should eq 0
        output.should contain "1 pass, 0 mismatches, 0 errors"
        errors.should be_empty
      end
    end

    it "opens the same checksum list and verifies relative paths from the same directory" do
      with_symlink_path do
        File.write("list.md5", "not a checksum list\n")
        File.write("target/list.md5", "d41d8cd98f00b204e9800998ecf8427e  payload.txt\n")
        File.write("target/payload.txt", "")

        status, output, errors = run_path_test("-A", "link/../list.md5")
        status.should eq 0
        output.should contain File.join(Dir.current, "link/../list.md5")
        output.should contain "1 pass, 0 mismatches, 0 errors"
        errors.should be_empty
      end
    end

    it "reports the mismatched file's size and continues with the next record" do
      with_symlink_path do
        File.write("target/payload.txt", "wrong")
        File.write("empty.txt", "")
        File.write("list.md5", "d41d8cd98f00b204e9800998ecf8427e  link/../payload.txt\n" +
                               "d41d8cd98f00b204e9800998ecf8427e  empty.txt\n")

        status, output, errors = run_path_test("-A", "list.md5")
        status.should eq 1
        output.should contain "#{File.join(Dir.current, "link/../payload.txt")}\t(5 bytes)"
        output.should contain "1 pass, 1 mismatch, 0 errors"
        errors.should be_empty
      end
    end
  end
{% end %}
