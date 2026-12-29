// Generated once from a real temporary repository with Git 2.54; tests never run git.
// <TAB>, <SP> and <NUL> mark characters that editors may strip; they are expanded when read.
import Foundation

enum RealDiffFixtures {
    static let defaultOutput = expand(#"""
    diff --git a/ lead.txt b/ lead.txt
    index 587be6b..975fbec 100644
    --- a/ lead.txt<TAB>
    +++ b/ lead.txt<TAB>
    @@ -1 +1 @@
    -x
    +y
    diff --git "a/back\\slash.txt" "b/back\\slash.txt"
    index 587be6b..975fbec 100644
    --- "a/back\\slash.txt"
    +++ "b/back\\slash.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/bin big.bin b/bin big.bin
    index 92cb4d5..29cfde7 100644
    Binary files a/bin big.bin and b/bin big.bin differ
    diff --git a/bin del.bin b/bin del.bin
    deleted file mode 100644
    index 9aad520..0000000
    Binary files a/bin del.bin and /dev/null differ
    diff --git a/bin mod.bin b/bin mod.bin
    index 1f9ae9a..4f1f140 100644
    Binary files a/bin mod.bin and b/bin mod.bin differ
    diff --git a/bin mode.bin b/bin mode.bin
    old mode 100644
    new mode 100755
    diff --git a/bin new sp.bin b/bin new sp.bin
    new file mode 100644
    index 0000000..8f67a91
    Binary files /dev/null and b/bin new sp.bin differ
    diff --git a/bin new.bin b/bin new.bin
    new file mode 100644
    index 0000000..aa6c998
    Binary files /dev/null and b/bin new.bin differ
    diff --git a/bin ren.bin b/bin ren new.bin
    similarity index 100%
    rename from bin ren.bin
    rename to bin ren new.bin
    diff --git "a/bin\"q.bin" "b/bin\"q.bin"
    index 561d55f..e64b472 100644
    Binary files "a/bin\"q.bin" and "b/bin\"q.bin" differ
    diff --git "a/caf\303\251.txt" "b/caf\303\251.txt"
    index 587be6b..975fbec 100644
    --- "a/caf\303\251.txt"
    +++ "b/caf\303\251.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/cp dst copy.txt b/cp dst copy.txt
    new file mode 100644
    index 0000000..27df8b9
    --- /dev/null
    +++ b/cp dst copy.txt<TAB>
    @@ -0,0 +1,11 @@
    +a
    +b
    +c
    +d
    +e
    +f
    +g
    +h
    +i
    +j
    +k
    diff --git a/cp src.txt b/cp src.txt
    index 92dfa21..a99bdad 100644
    --- a/cp src.txt<TAB>
    +++ b/cp src.txt<TAB>
    @@ -8,3 +8,4 @@ g
     h
     i
     j
    +a
    diff --git a/dir b/in b.txt b/dir b/in b.txt
    index 4cb29ea..ddc897f 100644
    --- a/dir b/in b.txt<TAB>
    +++ b/dir b/in b.txt<TAB>
    @@ -1,3 +1,3 @@
     one
    -two
    +TWO
     three
    diff --git a/empty new.txt b/empty new.txt
    new file mode 100644
    index 0000000..e69de29
    diff --git a/link b/link
    new file mode 120000
    index 0000000..4cbb553
    --- /dev/null
    +++ b/link
    @@ -0,0 +1 @@
    +target.txt
    \ No newline at end of file
    diff --git "a/q\"uote.txt" "b/q\"uote.txt"
    index 587be6b..975fbec 100644
    --- "a/q\"uote.txt"
    +++ "b/q\"uote.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/same.txt b/ren dst.txt
    similarity index 87%
    rename from same.txt
    rename to ren dst.txt
    index 71ac1b5..b9a82af 100644
    --- a/same.txt
    +++ b/ren dst.txt<TAB>
    @@ -5,4 +5,4 @@ d
     e
     f
     g
    -h
    +H
    diff --git a/run me.sh b/run me.sh
    old mode 100644
    new mode 100755
    diff --git a/ren src.txt b/same copy ren.txt
    similarity index 100%
    rename from ren src.txt
    rename to same copy ren.txt
    diff --git a/sp ace.txt b/sp ace.txt
    index 4cb29ea..ddc897f 100644
    --- a/sp ace.txt<TAB>
    +++ b/sp ace.txt<TAB>
    @@ -1,3 +1,3 @@
     one
    -two
    +TWO
     three
    diff --git a/swap.txt b/swap.txt
    deleted file mode 100644
    index c57f823..0000000
    --- a/swap.txt
    +++ /dev/null
    @@ -1 +0,0 @@
    -swap
    diff --git a/swap.txt b/swap.txt
    new file mode 120000
    index 0000000..4cbb553
    --- /dev/null
    +++ b/swap.txt
    @@ -0,0 +1 @@
    +target.txt
    \ No newline at end of file
    diff --git "a/tab\there.txt" "b/tab\there.txt"
    index 587be6b..975fbec 100644
    --- "a/tab\there.txt"
    +++ "b/tab\there.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/trail.txt  b/trail.txt<SP>
    index 587be6b..975fbec 100644
    --- a/trail.txt <TAB>
    +++ b/trail.txt <TAB>
    @@ -1 +1 @@
    -x
    +y
    diff --git "a/\346\227\245\346\234\254.txt" "b/\346\227\245\346\234\254.txt"
    index 587be6b..975fbec 100644
    --- "a/\346\227\245\346\234\254.txt"
    +++ "b/\346\227\245\346\234\254.txt"
    @@ -1 +1 @@
    -x
    +y
    """#)

    static let binaryOutput = expand(#"""
    diff --git a/ lead.txt b/ lead.txt
    index 587be6b..975fbec 100644
    --- a/ lead.txt<TAB>
    +++ b/ lead.txt<TAB>
    @@ -1 +1 @@
    -x
    +y
    diff --git "a/back\\slash.txt" "b/back\\slash.txt"
    index 587be6b..975fbec 100644
    --- "a/back\\slash.txt"
    +++ "b/back\\slash.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/bin big.bin b/bin big.bin
    index 92cb4d5e564c4ed72ac34e04e5c8db47cd62a8e1..29cfde7591377ba69c9a5e3ad2ef84028db415fc 100644
    GIT binary patch
    delta 17
    Xcmcc1eV2Q~9wwG3AlQ6>NtPJ^Kt~2Z

    delta 17
    Zcmcc1eV2Q~9wwIJ*@iDSA7GMY1^`8C2LJ#7

    diff --git a/bin del.bin b/bin del.bin
    deleted file mode 100644
    index 9aad5206cf80e6890ab93534b67bd58c387c6319..0000000000000000000000000000000000000000
    GIT binary patch
    literal 0
    HcmV?d00001

    literal 101
    zcmV-r0Gj^*VB+o|0+-&+KA65b#`$M{>md-9vfE3@gqO)d%PGG*XDsoqSk?|xTrYAC
    z-%Uae(Y?Ul_%9lmHqqeFpks!9;Yu<XLQ3ot+q?9lMEPZG7Q`#vC0DrDqI)mSxF6D8
    H>+-9&PL(wM

    diff --git a/bin mod.bin b/bin mod.bin
    index 1f9ae9ab51f20cc8d8cacb5342b49908f393af8b..4f1f14080eb83e888aa016de2fc292ef3b56ccc0 100644
    GIT binary patch
    literal 321
    zcmV-H0lxkKYk8hQz>MPk1ULyfT4~tJWDCUT!4(k9k#6#eo`JUrI((*R)uo-UumU&%
    z>H=%tB8RZC;7J<wHLNK29D!&YIq`(|?F-eiV+nU|yn%1u+uOzR{&JK&<3iSbX3eyg
    z8#~M^bHXe9?j|k;AGsDZ*=fY}k&mtoOKJiw|BP3{a<+P20!Z)=(#gl+8XjNV4b7IW
    zkob_qOS}pc@fP@#JB_R&>oM9<$<A^q@f$VWkb&ss!G#Mcla90JvV;w7iGK9&z_5wC
    zdHIdM07b9uo`U#cWDA;YcwbKJy^jgtKi1;^J42H!eb(qoV&FsBIF3ir)cRMkY4NOL
    z;bs0pUVwsU90oQuj@(Gf?m-76)|yJv#rVHawds(DVPnGAnn{eWmA0qrDmRLT|IbX<
    T-f`zujUmPIfQ)<Fim4Qwf2ykp

    literal 301
    zcmV+|0n+{ey4A-3!Ad|3)&|rY31{8EC9L2<(+YVQ`&0pTE;iHAu*7x{$Ts&KKVFu<
    z9L<8ew|m`Ek?77@*3gH$n8j+fZV_;`%hINp^VfOEgb?ARuoV2vQSSr02BkqG<SoL3
    z$>6hU3i?JAm63?O^9X_9K5is4HQ>dES^&B@VYtvnUH!OiNV{Zq>$^nTHGu9ajM1r#
    z&7dt1g0@*8y($2`uYFH6hb}rDTL&r#Ia;a~-&9L16Wo;CT;N#D>ok3bZrO(`b>)$n
    z=lC2k6GdCC^TV1W|HBWE)A8>w6yfgk18A^ErW|CL4<hiQ9U^_0&W-NX?iKSm3zV{t
    z>ii9jb?iGd8MNFj?U?Xo32!;;&LQ0W5}$9mg%E~$mCiM>F>-_n{Qr?*??;B(GuE04

    diff --git a/bin mode.bin b/bin mode.bin
    old mode 100644
    new mode 100755
    diff --git a/bin new sp.bin b/bin new sp.bin
    new file mode 100644
    index 0000000000000000000000000000000000000000..8f67a91b1e2f45443271677a21227b77bf6214fa
    GIT binary patch
    literal 91
    zcmV-h0Hpr_F6p8p7sroamaf$OID@mOvMQ6)EhABLI#Aw4JA0H@3AZi<$`EP(Cr9)|
    x=m_yny$3AR03)r_xCheIvNCY3==LT(bGiNy9s)4Rd@iwLY8T=9Mp-;z2<w@)DlGs2

    literal 0
    HcmV?d00001

    diff --git a/bin new.bin b/bin new.bin
    new file mode 100644
    index 0000000000000000000000000000000000000000..aa6c998c4fe7753b9102aeea50257b147ffd2c08
    GIT binary patch
    literal 151
    zcmV;I0BHXJhB1Zs&UQ|4JW!a?5|5ylHJDJuZ~xsIaBP;qu(Ik!Y<Gx3?;=9;hoeeP
    zLdkng&1ns^<Vyc2CRult6CmCIn>oj`UF1ANHE=Ugfz`f9i1{4BLZsn69U-@81+nSP
    z`F6qb$>-@SgG?|0>PmNe9QYjmpdYdyV6}<92Hu*moz;0K6rWh7ORBb>hcn7Y^GJV|
    FUtu?6OL71J

    literal 0
    HcmV?d00001

    diff --git a/bin ren.bin b/bin ren new.bin
    similarity index 100%
    rename from bin ren.bin
    rename to bin ren new.bin
    diff --git "a/bin\"q.bin" "b/bin\"q.bin"
    index 561d55f474a7f0cad2b6e52719f6c803a1e1c49e..e64b47261f462337d73fd851e85276e588dd3ef3 100644
    GIT binary patch
    literal 121
    zcmV-<0EYhneb*KE`IQXxAj6ojw`!TH6{Ui<wj0x%)!dBHK*+KA+Xer0mDBnsg(&$7
    zC<`S`dku6-puv`mY54@M6}u$dvDiU{mX%7Y3Uhs|du>*a270%cIJv_n^b6pisZfd;
    b%i(u+zo~9Tv{KvA5ZMLZP6y4-p0wx~ORPU=

    literal 101
    zcmV-r0Gj^*c6_TzEr|R8$&JX}sxQ0!vSnnGB43#<O(E}m;5H}4wF}jDrYts0>#bVX
    zi&@R)A;5?fzr;dZOB3=X1r?|p7gTuqaJgOAPIln*6Cmsb57%fErJC2<n52-I%$(}u
    HKhnGW-!n6>

    diff --git "a/caf\303\251.txt" "b/caf\303\251.txt"
    index 587be6b..975fbec 100644
    --- "a/caf\303\251.txt"
    +++ "b/caf\303\251.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/cp dst copy.txt b/cp dst copy.txt
    new file mode 100644
    index 0000000..27df8b9
    --- /dev/null
    +++ b/cp dst copy.txt<TAB>
    @@ -0,0 +1,11 @@
    +a
    +b
    +c
    +d
    +e
    +f
    +g
    +h
    +i
    +j
    +k
    diff --git a/cp src.txt b/cp src.txt
    index 92dfa21..a99bdad 100644
    --- a/cp src.txt<TAB>
    +++ b/cp src.txt<TAB>
    @@ -8,3 +8,4 @@ g
     h
     i
     j
    +a
    diff --git a/dir b/in b.txt b/dir b/in b.txt
    index 4cb29ea..ddc897f 100644
    --- a/dir b/in b.txt<TAB>
    +++ b/dir b/in b.txt<TAB>
    @@ -1,3 +1,3 @@
     one
    -two
    +TWO
     three
    diff --git a/empty new.txt b/empty new.txt
    new file mode 100644
    index 0000000..e69de29
    diff --git a/link b/link
    new file mode 120000
    index 0000000..4cbb553
    --- /dev/null
    +++ b/link
    @@ -0,0 +1 @@
    +target.txt
    \ No newline at end of file
    diff --git "a/q\"uote.txt" "b/q\"uote.txt"
    index 587be6b..975fbec 100644
    --- "a/q\"uote.txt"
    +++ "b/q\"uote.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/same.txt b/ren dst.txt
    similarity index 87%
    rename from same.txt
    rename to ren dst.txt
    index 71ac1b5..b9a82af 100644
    --- a/same.txt
    +++ b/ren dst.txt<TAB>
    @@ -5,4 +5,4 @@ d
     e
     f
     g
    -h
    +H
    diff --git a/run me.sh b/run me.sh
    old mode 100644
    new mode 100755
    diff --git a/ren src.txt b/same copy ren.txt
    similarity index 100%
    rename from ren src.txt
    rename to same copy ren.txt
    diff --git a/sp ace.txt b/sp ace.txt
    index 4cb29ea..ddc897f 100644
    --- a/sp ace.txt<TAB>
    +++ b/sp ace.txt<TAB>
    @@ -1,3 +1,3 @@
     one
    -two
    +TWO
     three
    diff --git a/swap.txt b/swap.txt
    deleted file mode 100644
    index c57f823..0000000
    --- a/swap.txt
    +++ /dev/null
    @@ -1 +0,0 @@
    -swap
    diff --git a/swap.txt b/swap.txt
    new file mode 120000
    index 0000000..4cbb553
    --- /dev/null
    +++ b/swap.txt
    @@ -0,0 +1 @@
    +target.txt
    \ No newline at end of file
    diff --git "a/tab\there.txt" "b/tab\there.txt"
    index 587be6b..975fbec 100644
    --- "a/tab\there.txt"
    +++ "b/tab\there.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/trail.txt  b/trail.txt<SP>
    index 587be6b..975fbec 100644
    --- a/trail.txt <TAB>
    +++ b/trail.txt <TAB>
    @@ -1 +1 @@
    -x
    +y
    diff --git "a/\346\227\245\346\234\254.txt" "b/\346\227\245\346\234\254.txt"
    index 587be6b..975fbec 100644
    --- "a/\346\227\245\346\234\254.txt"
    +++ "b/\346\227\245\346\234\254.txt"
    @@ -1 +1 @@
    -x
    +y
    """#)

    static let unquotedUnicode = expand(#"""
    diff --git a/ lead.txt b/ lead.txt
    index 587be6b..975fbec 100644
    --- a/ lead.txt<TAB>
    +++ b/ lead.txt<TAB>
    @@ -1 +1 @@
    -x
    +y
    diff --git "a/back\\slash.txt" "b/back\\slash.txt"
    index 587be6b..975fbec 100644
    --- "a/back\\slash.txt"
    +++ "b/back\\slash.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/bin big.bin b/bin big.bin
    index 92cb4d5..29cfde7 100644
    Binary files a/bin big.bin and b/bin big.bin differ
    diff --git a/bin del.bin b/bin del.bin
    deleted file mode 100644
    index 9aad520..0000000
    Binary files a/bin del.bin and /dev/null differ
    diff --git a/bin mod.bin b/bin mod.bin
    index 1f9ae9a..4f1f140 100644
    Binary files a/bin mod.bin and b/bin mod.bin differ
    diff --git a/bin mode.bin b/bin mode.bin
    old mode 100644
    new mode 100755
    diff --git a/bin new sp.bin b/bin new sp.bin
    new file mode 100644
    index 0000000..8f67a91
    Binary files /dev/null and b/bin new sp.bin differ
    diff --git a/bin new.bin b/bin new.bin
    new file mode 100644
    index 0000000..aa6c998
    Binary files /dev/null and b/bin new.bin differ
    diff --git a/bin ren.bin b/bin ren new.bin
    similarity index 100%
    rename from bin ren.bin
    rename to bin ren new.bin
    diff --git "a/bin\"q.bin" "b/bin\"q.bin"
    index 561d55f..e64b472 100644
    Binary files "a/bin\"q.bin" and "b/bin\"q.bin" differ
    diff --git a/café.txt b/café.txt
    index 587be6b..975fbec 100644
    --- a/café.txt
    +++ b/café.txt
    @@ -1 +1 @@
    -x
    +y
    diff --git a/cp dst copy.txt b/cp dst copy.txt
    new file mode 100644
    index 0000000..27df8b9
    --- /dev/null
    +++ b/cp dst copy.txt<TAB>
    @@ -0,0 +1,11 @@
    +a
    +b
    +c
    +d
    +e
    +f
    +g
    +h
    +i
    +j
    +k
    diff --git a/cp src.txt b/cp src.txt
    index 92dfa21..a99bdad 100644
    --- a/cp src.txt<TAB>
    +++ b/cp src.txt<TAB>
    @@ -8,3 +8,4 @@ g
     h
     i
     j
    +a
    diff --git a/dir b/in b.txt b/dir b/in b.txt
    index 4cb29ea..ddc897f 100644
    --- a/dir b/in b.txt<TAB>
    +++ b/dir b/in b.txt<TAB>
    @@ -1,3 +1,3 @@
     one
    -two
    +TWO
     three
    diff --git a/empty new.txt b/empty new.txt
    new file mode 100644
    index 0000000..e69de29
    diff --git a/link b/link
    new file mode 120000
    index 0000000..4cbb553
    --- /dev/null
    +++ b/link
    @@ -0,0 +1 @@
    +target.txt
    \ No newline at end of file
    diff --git "a/q\"uote.txt" "b/q\"uote.txt"
    index 587be6b..975fbec 100644
    --- "a/q\"uote.txt"
    +++ "b/q\"uote.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/same.txt b/ren dst.txt
    similarity index 87%
    rename from same.txt
    rename to ren dst.txt
    index 71ac1b5..b9a82af 100644
    --- a/same.txt
    +++ b/ren dst.txt<TAB>
    @@ -5,4 +5,4 @@ d
     e
     f
     g
    -h
    +H
    diff --git a/run me.sh b/run me.sh
    old mode 100644
    new mode 100755
    diff --git a/ren src.txt b/same copy ren.txt
    similarity index 100%
    rename from ren src.txt
    rename to same copy ren.txt
    diff --git a/sp ace.txt b/sp ace.txt
    index 4cb29ea..ddc897f 100644
    --- a/sp ace.txt<TAB>
    +++ b/sp ace.txt<TAB>
    @@ -1,3 +1,3 @@
     one
    -two
    +TWO
     three
    diff --git a/swap.txt b/swap.txt
    deleted file mode 100644
    index c57f823..0000000
    --- a/swap.txt
    +++ /dev/null
    @@ -1 +0,0 @@
    -swap
    diff --git a/swap.txt b/swap.txt
    new file mode 120000
    index 0000000..4cbb553
    --- /dev/null
    +++ b/swap.txt
    @@ -0,0 +1 @@
    +target.txt
    \ No newline at end of file
    diff --git "a/tab\there.txt" "b/tab\there.txt"
    index 587be6b..975fbec 100644
    --- "a/tab\there.txt"
    +++ "b/tab\there.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/trail.txt  b/trail.txt<SP>
    index 587be6b..975fbec 100644
    --- a/trail.txt <TAB>
    +++ b/trail.txt <TAB>
    @@ -1 +1 @@
    -x
    +y
    diff --git a/日本.txt b/日本.txt
    index 587be6b..975fbec 100644
    --- a/日本.txt
    +++ b/日本.txt
    @@ -1 +1 @@
    -x
    +y
    """#)

    static let copyDetection = expand(#"""
    diff --git a/ lead.txt b/ lead.txt
    index 587be6b..975fbec 100644
    --- a/ lead.txt<TAB>
    +++ b/ lead.txt<TAB>
    @@ -1 +1 @@
    -x
    +y
    diff --git "a/back\\slash.txt" "b/back\\slash.txt"
    index 587be6b..975fbec 100644
    --- "a/back\\slash.txt"
    +++ "b/back\\slash.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/bin big.bin b/bin big.bin
    index 92cb4d5..29cfde7 100644
    Binary files a/bin big.bin and b/bin big.bin differ
    diff --git a/bin del.bin b/bin del.bin
    deleted file mode 100644
    index 9aad520..0000000
    Binary files a/bin del.bin and /dev/null differ
    diff --git a/bin mod.bin b/bin mod.bin
    index 1f9ae9a..4f1f140 100644
    Binary files a/bin mod.bin and b/bin mod.bin differ
    diff --git a/bin mode.bin b/bin mode.bin
    old mode 100644
    new mode 100755
    diff --git a/bin new sp.bin b/bin new sp.bin
    new file mode 100644
    index 0000000..8f67a91
    Binary files /dev/null and b/bin new sp.bin differ
    diff --git a/bin new.bin b/bin new.bin
    new file mode 100644
    index 0000000..aa6c998
    Binary files /dev/null and b/bin new.bin differ
    diff --git a/bin ren.bin b/bin ren new.bin
    similarity index 100%
    rename from bin ren.bin
    rename to bin ren new.bin
    diff --git "a/bin\"q.bin" "b/bin\"q.bin"
    index 561d55f..e64b472 100644
    Binary files "a/bin\"q.bin" and "b/bin\"q.bin" differ
    diff --git "a/caf\303\251.txt" "b/caf\303\251.txt"
    index 587be6b..975fbec 100644
    --- "a/caf\303\251.txt"
    +++ "b/caf\303\251.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/cp src.txt b/cp dst copy.txt
    similarity index 90%
    copy from cp src.txt
    copy to cp dst copy.txt
    index 92dfa21..27df8b9 100644
    --- a/cp src.txt<TAB>
    +++ b/cp dst copy.txt<TAB>
    @@ -8,3 +8,4 @@ g
     h
     i
     j
    +k
    diff --git a/cp src.txt b/cp src.txt
    index 92dfa21..a99bdad 100644
    --- a/cp src.txt<TAB>
    +++ b/cp src.txt<TAB>
    @@ -8,3 +8,4 @@ g
     h
     i
     j
    +a
    diff --git a/dir b/in b.txt b/dir b/in b.txt
    index 4cb29ea..ddc897f 100644
    --- a/dir b/in b.txt<TAB>
    +++ b/dir b/in b.txt<TAB>
    @@ -1,3 +1,3 @@
     one
    -two
    +TWO
     three
    diff --git a/empty new.txt b/empty new.txt
    new file mode 100644
    index 0000000..e69de29
    diff --git a/link b/link
    new file mode 120000
    index 0000000..4cbb553
    --- /dev/null
    +++ b/link
    @@ -0,0 +1 @@
    +target.txt
    \ No newline at end of file
    diff --git "a/q\"uote.txt" "b/q\"uote.txt"
    index 587be6b..975fbec 100644
    --- "a/q\"uote.txt"
    +++ "b/q\"uote.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/same.txt b/ren dst.txt
    similarity index 87%
    rename from same.txt
    rename to ren dst.txt
    index 71ac1b5..b9a82af 100644
    --- a/same.txt
    +++ b/ren dst.txt<TAB>
    @@ -5,4 +5,4 @@ d
     e
     f
     g
    -h
    +H
    diff --git a/run me.sh b/run me.sh
    old mode 100644
    new mode 100755
    diff --git a/ren src.txt b/same copy ren.txt
    similarity index 100%
    rename from ren src.txt
    rename to same copy ren.txt
    diff --git a/sp ace.txt b/sp ace.txt
    index 4cb29ea..ddc897f 100644
    --- a/sp ace.txt<TAB>
    +++ b/sp ace.txt<TAB>
    @@ -1,3 +1,3 @@
     one
    -two
    +TWO
     three
    diff --git a/swap.txt b/swap.txt
    deleted file mode 100644
    index c57f823..0000000
    --- a/swap.txt
    +++ /dev/null
    @@ -1 +0,0 @@
    -swap
    diff --git a/swap.txt b/swap.txt
    new file mode 120000
    index 0000000..4cbb553
    --- /dev/null
    +++ b/swap.txt
    @@ -0,0 +1 @@
    +target.txt
    \ No newline at end of file
    diff --git "a/tab\there.txt" "b/tab\there.txt"
    index 587be6b..975fbec 100644
    --- "a/tab\there.txt"
    +++ "b/tab\there.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/trail.txt  b/trail.txt<SP>
    index 587be6b..975fbec 100644
    --- a/trail.txt <TAB>
    +++ b/trail.txt <TAB>
    @@ -1 +1 @@
    -x
    +y
    diff --git "a/\346\227\245\346\234\254.txt" "b/\346\227\245\346\234\254.txt"
    index 587be6b..975fbec 100644
    --- "a/\346\227\245\346\234\254.txt"
    +++ "b/\346\227\245\346\234\254.txt"
    @@ -1 +1 @@
    -x
    +y
    """#)

    static let combinedConflict = expand(#"""
    diff --cc conf.txt
    index 4286f42,1f9d725..0000000
    --- a/conf.txt
    +++ b/conf.txt
    @@@ -1,1 -1,1 +1,5 @@@
    ++<<<<<<< HEAD
     +r
    ++=======
    + l
    ++>>>>>>> l
    """#)

    static let submoduleChange = expand(#"""
    diff --git a/sub b/sub
    index 1111111..2222222 160000
    --- a/sub
    +++ b/sub
    @@ -1 +1 @@
    -Subproject commit 1111111111111111111111111111111111111111
    +Subproject commit 2222222222222222222222222222222222222222
    """#)

    static let submoduleRemoval = expand(#"""
    diff --git a/sub b/sub
    deleted file mode 160000
    index 2222222..0000000
    --- a/sub
    +++ /dev/null
    @@ -1 +0,0 @@
    -Subproject commit 2222222222222222222222222222222222222222
    """#)

    static let invalidUTF8Path = expand(#"""
    diff --git a/ lead.txt b/ lead.txt
    index 587be6b..975fbec 100644
    --- a/ lead.txt<TAB>
    +++ b/ lead.txt<TAB>
    @@ -1 +1 @@
    -x
    +y
    diff --git "a/back\\slash.txt" "b/back\\slash.txt"
    index 587be6b..975fbec 100644
    --- "a/back\\slash.txt"
    +++ "b/back\\slash.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git "a/bad\377.txt" "b/bad\377.txt"
    new file mode 100644
    index 0000000..67be85f
    --- /dev/null
    +++ "b/bad\377.txt"
    @@ -0,0 +1 @@
    +bad
    diff --git a/bin big.bin b/bin big.bin
    index 92cb4d5..29cfde7 100644
    Binary files a/bin big.bin and b/bin big.bin differ
    diff --git a/bin del.bin b/bin del.bin
    deleted file mode 100644
    index 9aad520..0000000
    Binary files a/bin del.bin and /dev/null differ
    diff --git a/bin mod.bin b/bin mod.bin
    index 1f9ae9a..4f1f140 100644
    Binary files a/bin mod.bin and b/bin mod.bin differ
    diff --git a/bin mode.bin b/bin mode.bin
    old mode 100644
    new mode 100755
    diff --git a/bin new sp.bin b/bin new sp.bin
    new file mode 100644
    index 0000000..8f67a91
    Binary files /dev/null and b/bin new sp.bin differ
    diff --git a/bin new.bin b/bin new.bin
    new file mode 100644
    index 0000000..aa6c998
    Binary files /dev/null and b/bin new.bin differ
    diff --git a/bin ren.bin b/bin ren new.bin
    similarity index 100%
    rename from bin ren.bin
    rename to bin ren new.bin
    diff --git "a/bin\"q.bin" "b/bin\"q.bin"
    index 561d55f..e64b472 100644
    Binary files "a/bin\"q.bin" and "b/bin\"q.bin" differ
    diff --git "a/caf\303\251.txt" "b/caf\303\251.txt"
    index 587be6b..975fbec 100644
    --- "a/caf\303\251.txt"
    +++ "b/caf\303\251.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/cp dst copy.txt b/cp dst copy.txt
    new file mode 100644
    index 0000000..27df8b9
    --- /dev/null
    +++ b/cp dst copy.txt<TAB>
    @@ -0,0 +1,11 @@
    +a
    +b
    +c
    +d
    +e
    +f
    +g
    +h
    +i
    +j
    +k
    diff --git a/cp src.txt b/cp src.txt
    index 92dfa21..a99bdad 100644
    --- a/cp src.txt<TAB>
    +++ b/cp src.txt<TAB>
    @@ -8,3 +8,4 @@ g
     h
     i
     j
    +a
    diff --git a/dir b/in b.txt b/dir b/in b.txt
    index 4cb29ea..ddc897f 100644
    --- a/dir b/in b.txt<TAB>
    +++ b/dir b/in b.txt<TAB>
    @@ -1,3 +1,3 @@
     one
    -two
    +TWO
     three
    diff --git a/empty new.txt b/empty new.txt
    new file mode 100644
    index 0000000..e69de29
    diff --git a/link b/link
    new file mode 120000
    index 0000000..4cbb553
    --- /dev/null
    +++ b/link
    @@ -0,0 +1 @@
    +target.txt
    \ No newline at end of file
    diff --git "a/q\"uote.txt" "b/q\"uote.txt"
    index 587be6b..975fbec 100644
    --- "a/q\"uote.txt"
    +++ "b/q\"uote.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/same.txt b/ren dst.txt
    similarity index 87%
    rename from same.txt
    rename to ren dst.txt
    index 71ac1b5..b9a82af 100644
    --- a/same.txt
    +++ b/ren dst.txt<TAB>
    @@ -5,4 +5,4 @@ d
     e
     f
     g
    -h
    +H
    diff --git a/run me.sh b/run me.sh
    old mode 100644
    new mode 100755
    diff --git a/ren src.txt b/same copy ren.txt
    similarity index 100%
    rename from ren src.txt
    rename to same copy ren.txt
    diff --git a/sp ace.txt b/sp ace.txt
    index 4cb29ea..ddc897f 100644
    --- a/sp ace.txt<TAB>
    +++ b/sp ace.txt<TAB>
    @@ -1,3 +1,3 @@
     one
    -two
    +TWO
     three
    diff --git a/swap.txt b/swap.txt
    deleted file mode 100644
    index c57f823..0000000
    --- a/swap.txt
    +++ /dev/null
    @@ -1 +0,0 @@
    -swap
    diff --git a/swap.txt b/swap.txt
    new file mode 120000
    index 0000000..4cbb553
    --- /dev/null
    +++ b/swap.txt
    @@ -0,0 +1 @@
    +target.txt
    \ No newline at end of file
    diff --git "a/tab\there.txt" "b/tab\there.txt"
    index 587be6b..975fbec 100644
    --- "a/tab\there.txt"
    +++ "b/tab\there.txt"
    @@ -1 +1 @@
    -x
    +y
    diff --git a/trail.txt  b/trail.txt<SP>
    index 587be6b..975fbec 100644
    --- a/trail.txt <TAB>
    +++ b/trail.txt <TAB>
    @@ -1 +1 @@
    -x
    +y
    diff --git "a/\346\227\245\346\234\254.txt" "b/\346\227\245\346\234\254.txt"
    index 587be6b..975fbec 100644
    --- "a/\346\227\245\346\234\254.txt"
    +++ "b/\346\227\245\346\234\254.txt"
    @@ -1 +1 @@
    -x
    +y
    """#)

    static let statusLines = expand(#"""
    M  " lead.txt"
    M  "back\\slash.txt"
    M  "bin big.bin"
    D  "bin del.bin"
    M  "bin mod.bin"
    M  "bin mode.bin"
    A  "bin new sp.bin"
    A  "bin new.bin"
    R  "bin ren.bin" -> "bin ren new.bin"
    M  "bin\"q.bin"
    M  "caf\303\251.txt"
    A  "cp dst copy.txt"
    M  "cp src.txt"
    M  "dir b/in b.txt"
    A  "empty new.txt"
    A  link
    M  "q\"uote.txt"
    R  same.txt -> "ren dst.txt"
    M  "run me.sh"
    R  "ren src.txt" -> "same copy ren.txt"
    M  "sp ace.txt"
    T  swap.txt
    M  "tab\there.txt"
    M  "trail.txt "
    M  "\346\227\245\346\234\254.txt"
    """#)

    static let statusNUL = expand(newline: false, #"""
    M   lead.txt<NUL>M  back\slash.txt<NUL>M  bin big.bin<NUL>D  bin del.bin<NUL>M  bin mod.bin<NUL>M  bin mode.bin<NUL>A  bin new sp.bin<NUL>A  bin new.bin<NUL>R  bin ren new.bin<NUL>bin ren.bin<NUL>M  bin"q.bin<NUL>M  café.txt<NUL>A  cp dst copy.txt<NUL>M  cp src.txt<NUL>M  dir b/in b.txt<NUL>A  empty new.txt<NUL>A  link<NUL>M  q"uote.txt<NUL>R  ren dst.txt<NUL>same.txt<NUL>M  run me.sh<NUL>R  same copy ren.txt<NUL>ren src.txt<NUL>M  sp ace.txt<NUL>T  swap.txt<NUL>M  tab<TAB>here.txt<NUL>M  trail.txt <NUL>M  日本.txt<NUL>
    """#)

    static let statusLinesUnquoted = expand(#"""
    M  " lead.txt"
    M  "back\\slash.txt"
    M  "bin big.bin"
    D  "bin del.bin"
    M  "bin mod.bin"
    M  "bin mode.bin"
    A  "bin new sp.bin"
    A  "bin new.bin"
    R  "bin ren.bin" -> "bin ren new.bin"
    M  "bin\"q.bin"
    M  café.txt
    A  "cp dst copy.txt"
    M  "cp src.txt"
    M  "dir b/in b.txt"
    A  "empty new.txt"
    A  link
    M  "q\"uote.txt"
    R  same.txt -> "ren dst.txt"
    M  "run me.sh"
    R  "ren src.txt" -> "same copy ren.txt"
    M  "sp ace.txt"
    T  swap.txt
    M  "tab\there.txt"
    M  "trail.txt "
    M  日本.txt
    """#)

    static let statusLinesInvalidUTF8 = expand(#"""
    M  " lead.txt"
    M  "back\\slash.txt"
    AD "bad\377.txt"
    M  "bin big.bin"
    D  "bin del.bin"
    M  "bin mod.bin"
    M  "bin mode.bin"
    A  "bin new sp.bin"
    A  "bin new.bin"
    R  "bin ren.bin" -> "bin ren new.bin"
    M  "bin\"q.bin"
    M  "caf\303\251.txt"
    A  "cp dst copy.txt"
    M  "cp src.txt"
    M  "dir b/in b.txt"
    A  "empty new.txt"
    A  link
    M  "q\"uote.txt"
    R  same.txt -> "ren dst.txt"
    M  "run me.sh"
    R  "ren src.txt" -> "same copy ren.txt"
    M  "sp ace.txt"
    T  swap.txt
    M  "tab\there.txt"
    M  "trail.txt "
    M  "\346\227\245\346\234\254.txt"
    """#)

    static let statusConflict = expand(#"""
    AA conf.txt
    """#)

    private static func expand(newline: Bool = true, _ text: String) -> String {
        text.replacingOccurrences(of: "<TAB>", with: "\t")
            .replacingOccurrences(of: "<SP>", with: " ")
            .replacingOccurrences(of: "<NUL>", with: "\0")
            + (newline ? "\n" : "")
    }
}
