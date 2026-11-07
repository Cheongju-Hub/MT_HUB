# 폰트에 남길 글자 목록을 16진수로 출력한다. 인자로 소스 파일을 주면 거기 쓰인 한글도 더한다.
use strict;
use Encode;

my %c;
$c{$_} = 1 for 0x20..0x7E, 0xA0..0xFF;
$c{$_} = 1 for 0x2010..0x2027, 0x2030..0x203A, 0x20A9, 0x2190..0x2193, 0x2460..0x2473,
    0x2605, 0x2606, 0x2713..0x2716, 0x25CB, 0x25CF, 0x25A0, 0x25A1, 0x3000..0x3011, 0x301C, 0x30FB, 0xFF01..0xFF5E;
$c{$_} = 1 for 0x3131..0x318E;

# KS X 1001 한글 2,350자
for my $hi (0xB0..0xC8) {
  for my $lo (0xA1..0xFE) {
    my $o = ord(decode('euc-kr', chr($hi) . chr($lo)));
    $c{$o} = 1 if $o >= 0xAC00 && $o <= 0xD7A3;
  }
}

for my $file (@ARGV) {
  open(my $h, '<:raw', $file) or next;
  local $/;
  my $text = decode('utf-8', <$h>);
  close $h;
  for my $ch (split //, $text) {
    my $o = ord($ch);
    $c{$o} = 1 if $o >= 0xAC00 && $o <= 0xD7A3;
  }
}

print join(' ', map { sprintf('0x%X', $_) } sort { $a <=> $b } keys %c), "\n";
