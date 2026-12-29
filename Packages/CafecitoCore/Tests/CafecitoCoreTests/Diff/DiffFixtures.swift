import Foundation

enum DiffFixtures {
    static let multi = #"""
    diff --git a/added.txt b/added.txt
    new file mode 100644
    index 0000000..80ce8d9
    --- /dev/null
    +++ b/added.txt
    @@ -0,0 +1,2 @@
    +new1
    +new2
    diff --git a/crlf.txt b/crlf.txt
    index 0aa0f34..8793741 100644
    --- a/crlf.txt
    +++ b/crlf.txt
    @@ -1,2 +1,2 @@
     x<CR>
    -y<CR>
    +Z<CR>
    diff --git a/gone.txt b/gone.txt
    deleted file mode 100644
    index 422c2b7..0000000
    --- a/gone.txt
    +++ /dev/null
    @@ -1,2 +0,0 @@
    -a
    -b
    diff --git a/mode.sh b/mode.sh
    old mode 100644
    new mode 100755
    diff --git a/old-name.txt b/new-name.txt
    similarity index 100%
    rename from old-name.txt
    rename to new-name.txt
    diff --git a/nonl.txt b/nonl.txt
    index 1a9d148..b8520a8 100644
    --- a/nonl.txt
    +++ b/nonl.txt
    @@ -1 +1,2 @@
    -nonl
    \ No newline at end of file
    +nonl
    +more
    \ No newline at end of file
    diff --git a/plain.txt b/plain.txt
    index ac9837c..142b630 100644
    --- a/plain.txt
    +++ b/plain.txt
    @@ -2,7 +2,7 @@ line 1
     line 2
     line 3
     line 4
    -line 5
    +line five
     line 6
     line 7
     line 8
    @@ -22,7 +22,7 @@ line 21
     line 22
     line 23
     line 24
    -line 25
    +line twenty-five
     line 26
     line 27
     line 28
    diff --git a/ren-edit-src.txt b/ren-edit-src.txt
    new file mode 100644
    index 0000000..2834254
    --- /dev/null
    +++ b/ren-edit-src.txt
    @@ -0,0 +1,20 @@
    +ren 1
    +ren 2
    +ren 3
    +ren 4
    +ren 5
    +ren 6
    +ren 7
    +ren 8
    +ren 9
    +ren ten
    +ren 11
    +ren 12
    +ren 13
    +ren 14
    +ren 15
    +ren 16
    +ren 17
    +ren 18
    +ren 19
    +ren 20
    diff --git a/single.txt b/single.txt
    index 814f4a4..879de50 100644
    --- a/single.txt
    +++ b/single.txt
    @@ -1,2 +1,2 @@
     one
    -two
    +TWO
    diff --git a/tricky.txt b/tricky.txt
    index d8851e6..932ab19 100644
    --- a/tricky.txt
    +++ b/tricky.txt
    @@ -1,3 +1,3 @@
    --- dashes
    -++ plus
    +--- removed dash
    ++++ added plus
     mid
    """#.replacingOccurrences(of: "<CR>", with: "\r") + "\n"

    static let renameEdit = #"""
    diff --git a/new-name.txt b/renamed-edit.txt
    similarity index 93%
    rename from new-name.txt
    rename to renamed-edit.txt
    index 5a354bc..2834254 100644
    --- a/new-name.txt
    +++ b/renamed-edit.txt
    @@ -7,7 +7,7 @@ ren 6
     ren 7
     ren 8
     ren 9
    -ren 10
    +ren ten
     ren 11
     ren 12
     ren 13
    """# + "\n"

    static let copy = #"""
    diff --git a/plain.txt b/copy.txt
    similarity index 97%
    copy from plain.txt
    copy to copy.txt
    index 142b630..d10f5e0 100644
    --- a/plain.txt
    +++ b/copy.txt
    @@ -28,3 +28,4 @@ line 27
     line 28
     line 29
     line 30
    +extra
    """# + "\n"

    static let noRename = #"""
    diff --git a/added.txt b/added.txt
    new file mode 100644
    index 0000000..80ce8d9
    --- /dev/null
    +++ b/added.txt
    @@ -0,0 +1,2 @@
    +new1
    +new2
    diff --git a/crlf.txt b/crlf.txt
    index 0aa0f34..8793741 100644
    --- a/crlf.txt
    +++ b/crlf.txt
    @@ -1,2 +1,2 @@
     x<CR>
    -y<CR>
    +Z<CR>
    diff --git a/gone.txt b/gone.txt
    deleted file mode 100644
    index 422c2b7..0000000
    --- a/gone.txt
    +++ /dev/null
    @@ -1,2 +0,0 @@
    -a
    -b
    diff --git a/mode.sh b/mode.sh
    old mode 100644
    new mode 100755
    diff --git a/new-name.txt b/new-name.txt
    new file mode 100644
    index 0000000..5a354bc
    --- /dev/null
    +++ b/new-name.txt
    @@ -0,0 +1,20 @@
    +ren 1
    +ren 2
    +ren 3
    +ren 4
    +ren 5
    +ren 6
    +ren 7
    +ren 8
    +ren 9
    +ren 10
    +ren 11
    +ren 12
    +ren 13
    +ren 14
    +ren 15
    +ren 16
    +ren 17
    +ren 18
    +ren 19
    +ren 20
    diff --git a/nonl.txt b/nonl.txt
    index 1a9d148..b8520a8 100644
    --- a/nonl.txt
    +++ b/nonl.txt
    @@ -1 +1,2 @@
    -nonl
    \ No newline at end of file
    +nonl
    +more
    \ No newline at end of file
    diff --git a/old-name.txt b/old-name.txt
    deleted file mode 100644
    index 5a354bc..0000000
    --- a/old-name.txt
    +++ /dev/null
    @@ -1,20 +0,0 @@
    -ren 1
    -ren 2
    -ren 3
    -ren 4
    -ren 5
    -ren 6
    -ren 7
    -ren 8
    -ren 9
    -ren 10
    -ren 11
    -ren 12
    -ren 13
    -ren 14
    -ren 15
    -ren 16
    -ren 17
    -ren 18
    -ren 19
    -ren 20
    diff --git a/plain.txt b/plain.txt
    index ac9837c..142b630 100644
    --- a/plain.txt
    +++ b/plain.txt
    @@ -2,7 +2,7 @@ line 1
     line 2
     line 3
     line 4
    -line 5
    +line five
     line 6
     line 7
     line 8
    @@ -22,7 +22,7 @@ line 21
     line 22
     line 23
     line 24
    -line 25
    +line twenty-five
     line 26
     line 27
     line 28
    diff --git a/ren-edit-src.txt b/ren-edit-src.txt
    new file mode 100644
    index 0000000..2834254
    --- /dev/null
    +++ b/ren-edit-src.txt
    @@ -0,0 +1,20 @@
    +ren 1
    +ren 2
    +ren 3
    +ren 4
    +ren 5
    +ren 6
    +ren 7
    +ren 8
    +ren 9
    +ren ten
    +ren 11
    +ren 12
    +ren 13
    +ren 14
    +ren 15
    +ren 16
    +ren 17
    +ren 18
    +ren 19
    +ren 20
    diff --git a/single.txt b/single.txt
    index 814f4a4..879de50 100644
    --- a/single.txt
    +++ b/single.txt
    @@ -1,2 +1,2 @@
     one
    -two
    +TWO
    diff --git a/tricky.txt b/tricky.txt
    index d8851e6..932ab19 100644
    --- a/tricky.txt
    +++ b/tricky.txt
    @@ -1,3 +1,3 @@
    --- dashes
    -++ plus
    +--- removed dash
    ++++ added plus
     mid
    """#.replacingOccurrences(of: "<CR>", with: "\r") + "\n"

    static let plain = #"""
    diff --git a/single.txt b/single.txt
    index 814f4a4..879de50 100644
    --- a/single.txt
    +++ b/single.txt
    @@ -1,2 +1,2 @@
     one
    -two
    +TWO
    """# + "\n"

    static let added = #"""
    diff --git a/added.txt b/added.txt
    new file mode 100644
    index 0000000..80ce8d9
    --- /dev/null
    +++ b/added.txt
    @@ -0,0 +1,2 @@
    +new1
    +new2
    """# + "\n"

    static let deleted = #"""
    diff --git a/gone.txt b/gone.txt
    deleted file mode 100644
    index 422c2b7..0000000
    --- a/gone.txt
    +++ /dev/null
    @@ -1,2 +0,0 @@
    -a
    -b
    """# + "\n"

    static let rename = #"""
    diff --git a/old-name.txt b/new-name.txt
    similarity index 100%
    rename from old-name.txt
    rename to new-name.txt
    """# + "\n"

    static let mode = #"""
    diff --git a/mode.sh b/mode.sh
    old mode 100644
    new mode 100755
    """# + "\n"

    static let lookalikes = #"""
    diff --git a/tricky.txt b/tricky.txt
    index d8851e6..932ab19 100644
    --- a/tricky.txt
    +++ b/tricky.txt
    @@ -1,3 +1,3 @@
    --- dashes
    -++ plus
    +--- removed dash
    ++++ added plus
     mid
    """# + "\n"

    static let markers = #"""
    diff --git a/nonl.txt b/nonl.txt
    index 1a9d148..b8520a8 100644
    --- a/nonl.txt
    +++ b/nonl.txt
    @@ -1 +1,2 @@
    -nonl
    \ No newline at end of file
    +nonl
    +more
    \ No newline at end of file
    """# + "\n"

    static let omitted = #"""
    diff --git a/x b/x
    @@ -1 +1 @@
    -a
    +b
    """# + "\n"

    static let spaces = #"""
    diff --git a/a b/x b/b b/y
    --- a/a b/x
    +++ b/b b/y
    """# + "\n"

}
