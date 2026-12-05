module Verisum
  class App
    module Utils
      private def display_filepath(filename : String | Path) : String
        return filename.to_s unless option.absolute_path?

        path = Path[filename]
        return path.to_s if path.absolute?

        {% if flag?(:win32) %}
          drive, root = path.drive_and_root
          if drive && !root
            # C:foo is relative to C:'s current directory, not the process's current drive.
            begin
              return File.realpath(path)
            rescue File::Error
              # Missing files still need a display path for the error report.
            end
          end
          File.expand_path(path)
        {% else %}
          # Don't fold `link/..` lexically: it can point outside the parent of `link`.
          File.join(Dir.current, path)
        {% end %}
      end

      private def format_time_span(span : Time::Span)
        total_seconds = span.total_seconds

        if total_seconds < 10
          sprintf "%.2fs", total_seconds
        elsif total_seconds < 60
          sprintf "%.1fs", total_seconds
        elsif total_seconds < 3600
          minutes = span.minutes
          seconds = span.seconds
          String.build do |io|
            io << "#{minutes}m"
            io << " #{seconds}s" if seconds > 0
          end
        else
          hours = span.total_hours.to_i
          minutes = span.minutes
          seconds = span.seconds
          String.build do |io|
            io << "#{hours}h"
            io << " #{minutes}m" if minutes > 0
            io << " #{seconds}s" if seconds > 0
          end
        end
      end

      def remove_bom(line : String) : String
        b = {"\xEF\xBB\xBF", "\xFE\xFF", "\xFF\xFE\x00\x00", "\xFF\xFE", "\x00\x00\xFE\xFF"}.find do |bom|
          line.starts_with?(bom)
        end
        b ? line[b.size..-1] : line
      end
    end
  end
end
