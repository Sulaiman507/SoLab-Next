import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/solab_apk/services/value_calc_service.dart';

/// value_calc 工具的真值契约：进制/位宽换算、位运算、字节序、IEEE754、
/// 编解码、哈希/CRC、模运算，以及 steps[] 链式引用。
///
/// 取值全部用**已知真值**（CRC/哈希用标准校验向量 "123456789"），避免
/// 「实现和测试互相印证」——这类工具一旦算错，模型会拿错值去改包。
void main() {
  Map<String, dynamic> run(Map<String, dynamic> args) =>
      ValueCalcService.execute(args);

  String errorOf(Map<String, dynamic> result) => result['error'] as String;

  group('convert 进制与位宽', () {
    test('0x401000 给出全表示与 32 位小端', () {
      final r = run(<String, dynamic>{
        'action': 'convert',
        'value': '0x401000',
      });
      expect(r['ok'], isTrue);
      expect(r['decimal'], '4198400');
      expect(r['hex'], '0x401000');
      expect(r['hexUpper'], '0x401000');
      expect(r['binary'], '0b10000000001000000000000');
      final bit32 = r['bitWidths']['bit32'] as Map<String, dynamic>;
      expect(bit32['unsigned'], 4198400);
      expect(bit32['signed'], 4198400);
      expect(bit32['hex'], '0x00401000');
      expect(bit32['littleEndianHex'], '0x00104000');
    });

    test('负数按二补码展开 8/16/32/64 位', () {
      final r = run(<String, dynamic>{'action': 'convert', 'value': -42});
      expect(r['decimal'], '-42');
      expect(r['hex'], '-0x2a');
      final widths = r['bitWidths'] as Map<String, dynamic>;
      expect((widths['bit8'] as Map)['unsigned'], 214);
      expect((widths['bit8'] as Map)['signed'], -42);
      expect((widths['bit16'] as Map)['unsigned'], 65494);
      expect((widths['bit32'] as Map)['unsigned'], 4294967254);
      expect((widths['bit8'] as Map)['hex'], '0xd6');
    });

    test('64 位无符号超出 int64 时用字符串承载（不丢精度）', () {
      final r = run(<String, dynamic>{
        'action': 'convert',
        'value': '0xffffffffffffffff',
      });
      final bit64 = r['bitWidths']['bit64'] as Map<String, dynamic>;
      expect(bit64['unsigned'], '18446744073709551615');
      expect(bit64['signed'], '-1');
      expect(bit64['hex'], '0xffffffffffffffff');
      expect(bit64['littleEndianHex'], '0xffffffffffffffff');
    });

    test('可打印值附带 ascii，from=hex 解释裸串', () {
      expect(
        run(<String, dynamic>{'action': 'convert', 'value': '65'})['ascii'],
        'A',
      );
      final hexed = run(<String, dynamic>{
        'action': 'convert',
        'value': '401000',
        'from': 'hex',
      });
      expect(hexed['decimal'], '4198400');
    });

    test('批量 values 返回数组，单值返回扁平对象', () {
      final batch = run(<String, dynamic>{
        'action': 'convert',
        'values': <String>['0x10', '0o10', '0b10', '10'],
      });
      expect(batch['count'], 4);
      final values = batch['values'] as List;
      expect((values[0] as Map)['decimal'], '16');
      expect((values[1] as Map)['decimal'], '8');
      expect((values[2] as Map)['decimal'], '2');
      expect((values[3] as Map)['decimal'], '10');
    });

    test('非法输入结构化报错', () {
      expect(errorOf(run(<String, dynamic>{'action': 'convert'})), 'INVALID_ARGS');
      expect(
        errorOf(run(<String, dynamic>{'action': 'convert', 'value': 'zz'})),
        'INVALID_NUMBER',
      );
    });
  });

  group('bitwise 位运算', () {
    test('and/or/xor 按位宽掩码', () {
      final and = run(<String, dynamic>{
        'action': 'bitwise',
        'op': 'and',
        'a': '0xFF00',
        'b': '0x0FF0',
        'bitWidth': 32,
      });
      expect(and['resultHex'], '0x00000f00');
      final xor = run(<String, dynamic>{
        'action': 'bitwise',
        'op': 'xor',
        'a': '0xDEADBEEF',
        'b': '0xFFFFFFFF',
        'bitWidth': 32,
      });
      expect(xor['resultHex'], '0x21524110');
    });

    test('not 按位宽求反并给有符号值', () {
      final r = run(<String, dynamic>{
        'action': 'bitwise',
        'op': 'not',
        'a': '0x0F',
        'bitWidth': 8,
      });
      expect(r['resultHex'], '0xf0');
      expect(r['resultDecUnsigned'], '240');
      expect(r['resultDecSigned'], '-16');
    });

    test('shr 逻辑右移 vs sar 算术右移', () {
      final shr = run(<String, dynamic>{
        'action': 'bitwise',
        'op': 'shr',
        'a': '0x80000000',
        'b': 4,
        'bitWidth': 32,
      });
      expect(shr['resultHex'], '0x08000000');
      final sar = run(<String, dynamic>{
        'action': 'bitwise',
        'op': 'sar',
        'a': '0x80000000',
        'b': 4,
        'bitWidth': 32,
      });
      expect(sar['resultHex'], '0xf8000000');
      expect(sar['resultDecSigned'], '-134217728');
    });

    test('rol/ror 循环移位不离位', () {
      final rol = run(<String, dynamic>{
        'action': 'bitwise',
        'op': 'rol',
        'a': '0x81',
        'b': 1,
        'bitWidth': 8,
      });
      expect(rol['resultHex'], '0x03');
      final ror = run(<String, dynamic>{
        'action': 'bitwise',
        'op': 'ror',
        'a': '0x01',
        'b': 1,
        'bitWidth': 8,
      });
      expect(ror['resultHex'], '0x80');
    });

    test('缺 b / 非法 op 结构化报错', () {
      expect(
        errorOf(run(<String, dynamic>{'action': 'bitwise', 'op': 'and', 'a': '1'})),
        'INVALID_ARGS',
      );
      expect(
        errorOf(run(<String, dynamic>{'action': 'bitwise', 'op': 'nope', 'a': '1'})),
        'INVALID_ARGS',
      );
    });
  });

  group('endian 字节序', () {
    test('数值按给定宽度翻转', () {
      final r = run(<String, dynamic>{
        'action': 'endian',
        'value': '0x12345678',
        'widthBytes': 4,
      });
      expect(r['byteCount'], 4);
      expect(r['bigEndianHex'], '0x12345678');
      expect(r['littleEndianHex'], '0x78563412');
      expect(r['byteArray'], <int>[0x12, 0x34, 0x56, 0x78]);
    });

    test('字节流按字节翻转，不按数值解释', () {
      final r = run(<String, dynamic>{
        'action': 'endian',
        'value': '010203040506',
      });
      expect(r['interpretedAs'], 'hexByteStream');
      expect(r['littleEndianHex'], '0x060504030201');
      expect(r['hexFormatted'], '01 02 03 04 05 06');
    });

    test('from=dec 让裸数字保持数值语义', () {
      final r = run(<String, dynamic>{
        'action': 'endian',
        'value': '305419896',
        'from': 'dec',
        'widthBytes': 4,
      });
      expect(r['interpretedAs'], 'number');
      expect(r['bigEndianHex'], '0x12345678');
    });

    test('from=bin/oct 按该进制解释裸串（schema 声明的值必须真的可用）', () {
      final bin = run(<String, dynamic>{
        'action': 'endian',
        'value': '1010',
        'from': 'bin',
        'widthBytes': 2,
      });
      expect(
        bin['ok'],
        isTrue,
        reason: 'from=bin 是 schema 声明的合法值，不得被 INVALID_ARGS 拒绝',
      );
      expect(bin['interpretedAs'], 'number');
      expect(bin['bigEndianHex'], '0x000a');

      final oct = run(<String, dynamic>{
        'action': 'endian',
        'value': '17',
        'from': 'oct',
        'widthBytes': 1,
      });
      expect(oct['ok'], isTrue);
      expect(oct['bigEndianHex'], '0x0f');
    });

    test('from=bin 的非法二进制串按该进制报 INVALID_NUMBER', () {
      expect(
        errorOf(run(<String, dynamic>{
          'action': 'endian',
          'value': '102',
          'from': 'bin',
        })),
        'INVALID_NUMBER',
      );
    });

    test('非法输入结构化报错：既非数字也非十六进制', () {
      expect(
        errorOf(run(<String, dynamic>{'action': 'endian', 'value': 'zz'})),
        'INVALID_NUMBER',
      );
      expect(
        errorOf(run(<String, dynamic>{'action': 'endian', 'value': '0xzz'})),
        'INVALID_HEX',
      );
    });
  });

  group('float IEEE754', () {
    test('0x3f800000 拆到符号/指数/尾数', () {
      final f32 = run(<String, dynamic>{
        'action': 'float',
        'value': '0x3f800000',
      })['float32'] as Map<String, dynamic>;
      expect(f32['value'], 1.0);
      expect(f32['sign'], '+');
      expect(f32['rawExponentDec'], 127);
      expect(f32['biasedExponent'], 0);
      expect(f32['mantissaHex'], '0x000000');
      expect(f32['type'], 'normal');
    });

    test('十进制浮点编码成机器码', () {
      final r = run(<String, dynamic>{'action': 'float', 'value': '1.0'});
      expect((r['float32'] as Map)['hex'], '0x3f800000');
      expect((r['float64'] as Map)['hex'], '0x3ff0000000000000');
    });

    test('double 常量还原（smali const-wide 场景）', () {
      final f64 = run(<String, dynamic>{
        'action': 'float',
        'value': '0x400921fb54442d18',
      })['float64'] as Map<String, dynamic>;
      expect(f64['value'], closeTo(3.141592653589793, 1e-15));
      expect(f64['rawExponentDec'], 1024);
    });

    test('零/次正规/无穷/NaN 分类正确', () {
      String typeOf(String code) =>
          (run(<String, dynamic>{'action': 'float', 'value': code})['float32']
              as Map)['type'] as String;
      expect(typeOf('0x00000000'), 'zero');
      expect(typeOf('0x00000001'), 'subnormal');
      expect(typeOf('0x7f800000'), 'infinity');
      expect(typeOf('0x7fc00000'), 'nan');
    });

    test('超长机器码报错', () {
      expect(
        errorOf(run(<String, dynamic>{
          'action': 'float',
          'value': '0x112233445566778899',
        })),
        'INVALID_HEX',
      );
    });
  });

  group('codec 编解码', () {
    test('base64 往返（含 URL-safe 去填充）', () {
      final encoded = run(<String, dynamic>{
        'action': 'codec',
        'op': 'to_base64',
        'value': 'hi',
      });
      expect(encoded['base64'], 'aGk=');
      final decoded = run(<String, dynamic>{
        'action': 'codec',
        'op': 'from_base64',
        'value': 'aGk=',
      });
      expect(decoded['text'], 'hi');
      final urlSafe = run(<String, dynamic>{
        'action': 'codec',
        'op': 'to_base64',
        'value': '0xffffff',
        'format': 'hex',
        'urlSafe': true,
      });
      expect(urlSafe['base64'], '____');
    });

    test('base64 输出成 hex 便于继续位运算', () {
      final r = run(<String, dynamic>{
        'action': 'codec',
        'op': 'from_base64',
        'value': 'aGk=',
        'format': 'hex',
      });
      expect(r['hex'], '0x6869');
    });

    test('hex 与文本互转、URL 编解码', () {
      expect(
        run(<String, dynamic>{
          'action': 'codec',
          'op': 'to_hex',
          'value': 'AB',
        })['hex'],
        '0x4142',
      );
      expect(
        run(<String, dynamic>{
          'action': 'codec',
          'op': 'from_hex',
          'value': '0x4142',
        })['text'],
        'AB',
      );
      expect(
        run(<String, dynamic>{
          'action': 'codec',
          'op': 'url_encode',
          'value': 'a b&c',
        })['encoded'],
        'a%20b%26c',
      );
    });

    test('非法 base64 / 非 UTF-8 字节结构化报错，不返回乱码', () {
      expect(
        errorOf(run(<String, dynamic>{
          'action': 'codec',
          'op': 'from_base64',
          'value': '!!!!',
        })),
        'INVALID_BASE64',
      );
      expect(
        errorOf(run(<String, dynamic>{
          'action': 'codec',
          'op': 'from_hex',
          'value': '0xfffe',
        })),
        'INVALID_UTF8',
      );
      expect(
        errorOf(run(<String, dynamic>{
          'action': 'codec',
          'op': 'from_hex',
          'value': '0xabc',
        })),
        'INVALID_HEX',
      );
    });
  });

  group('hash / crc 标准校验向量', () {
    test('md5 / sha1 / sha256 对 "abc" 的已知值', () {
      final md5r = run(<String, dynamic>{
        'action': 'hash',
        'value': 'abc',
        'algorithm': 'md5',
      });
      expect(md5r['hex'], '900150983cd24fb0d6963f7d28e17f72');
      final sha1r = run(<String, dynamic>{
        'action': 'hash',
        'value': 'abc',
        'algorithm': 'sha1',
      });
      expect(sha1r['hex'], 'a9993e364706816aba3e25717850c26c9cd0d89d');
      final sha256r = run(<String, dynamic>{
        'action': 'hash',
        'value': 'abc',
        'algorithm': 'sha256',
      });
      expect(
        sha256r['hex'],
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('hex 输入格式按字节而非文本', () {
      final r = run(<String, dynamic>{
        'action': 'hash',
        'value': '0x616263',
        'format': 'hex',
        'algorithm': 'sha256',
      });
      expect(
        r['hex'],
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('CRC 校验向量 "123456789"（四个变体各自的标准值）', () {
      final crc32r = run(<String, dynamic>{
        'action': 'crc',
        'value': '123456789',
        'variant': 'crc32',
      });
      expect(crc32r['checksumHex'], '0xcbf43926');
      final ccitt = run(<String, dynamic>{
        'action': 'crc',
        'value': '123456789',
        'variant': 'crc16-ccitt',
      });
      expect(ccitt['checksumHex'], '0x29b1');
      final xmodem = run(<String, dynamic>{
        'action': 'crc',
        'value': '123456789',
        'variant': 'crc16-xmodem',
      });
      expect(xmodem['checksumHex'], '0x31c3');
      final modbus = run(<String, dynamic>{
        'action': 'crc',
        'value': '123456789',
        'variant': 'crc16-modbus',
      });
      expect(modbus['checksumHex'], '0x4b37');
    });

    test('缺 data 报错', () {
      expect(errorOf(run(<String, dynamic>{'action': 'hash'})), 'INVALID_ARGS');
      expect(errorOf(run(<String, dynamic>{'action': 'crc'})), 'INVALID_ARGS');
    });
  });

  group('mod 大数模运算', () {
    test('mod_pow / gcd 真值', () {
      final pow = run(<String, dynamic>{
        'action': 'mod',
        'op': 'mod_pow',
        'a': '2',
        'b': '10',
        'modulus': '1000',
      });
      expect(pow['resultDec'], '24');
      final gcd = run(<String, dynamic>{
        'action': 'mod',
        'op': 'gcd',
        'a': '462',
        'b': '1071',
      });
      expect(gcd['gcdDec'], '21');
    });

    test('mod_inverse 求 RSA 私钥指数形态的值', () {
      final r = run(<String, dynamic>{
        'action': 'mod',
        'op': 'mod_inverse',
        'a': '3',
        'modulus': '11',
      });
      expect(r['inverseDec'], '4');
    });

    test('不互素 / 零模数结构化报错', () {
      expect(
        errorOf(run(<String, dynamic>{
          'action': 'mod',
          'op': 'mod_inverse',
          'a': '4',
          'modulus': '8',
        })),
        'NO_MOD_INVERSE',
      );
      expect(
        errorOf(run(<String, dynamic>{
          'action': 'mod',
          'op': 'mod_pow',
          'a': '2',
          'b': '3',
          'modulus': '0',
        })),
        'INVALID_ARGS',
      );
    });
  });

  group('steps 链式执行', () {
    test(r'后续步骤可用 $step + field 引用前序结果（含点号路径）', () {
      final r = run(<String, dynamic>{
        'steps': <Map<String, dynamic>>[
          <String, dynamic>{'action': 'convert', 'value': '0x12345678'},
          <String, dynamic>{
            'action': 'endian',
            'value': <String, dynamic>{
              r'$step': 0,
              'field': 'bitWidths.bit32.littleEndianHex',
            },
          },
        ],
      });
      expect(r['ok'], isTrue);
      final steps = r['steps'] as List;
      expect(steps.length, 2);
      final second = steps[1] as Map<String, dynamic>;
      // 第 0 步给出的 32 位小端序再翻一次，应当回到原值——链式引用成立。
      expect(second['bigEndianHex'], '0x78563412');
      expect(second['littleEndianHex'], '0x12345678');
      expect((r['final'] as Map)['step'], 1);
    });

    test('前一步失败即停止，不产出后续假值', () {
      final r = run(<String, dynamic>{
        'steps': <Map<String, dynamic>>[
          <String, dynamic>{'action': 'convert', 'value': 'nope'},
          <String, dynamic>{
            'action': 'convert',
            'value': <String, dynamic>{r'$step': 0, 'field': 'decimal'},
          },
        ],
      });
      expect(r['ok'], isFalse);
      expect(r['error'], 'STEP_FAILED');
      expect(r['failedStep'], 0);
      expect((r['steps'] as List).length, 1);
    });

    test('越界引用 / 缺 field / 超过 8 步都报结构化错误', () {
      expect(
        errorOf(run(<String, dynamic>{
          'steps': <Map<String, dynamic>>[
            <String, dynamic>{
              'action': 'convert',
              'value': <String, dynamic>{r'$step': 3, 'field': 'hex'},
            },
          ],
        })),
        'INVALID_STEP_REF',
      );
      expect(
        errorOf(run(<String, dynamic>{
          'steps': <Map<String, dynamic>>[
            <String, dynamic>{'action': 'convert', 'value': '1'},
            <String, dynamic>{
              'action': 'convert',
              'value': <String, dynamic>{r'$step': 0},
            },
          ],
        })),
        'INVALID_STEP_REF',
      );
      expect(
        errorOf(run(<String, dynamic>{
          'steps': List<Map<String, dynamic>>.generate(
            9,
            (i) => <String, dynamic>{'action': 'convert', 'value': '$i'},
          ),
        })),
        'STEPS_TOO_MANY',
      );
    });
  });

  test('未知 action 与空调用都给出可恢复的结构化错误', () {
    expect(errorOf(run(<String, dynamic>{})), 'INVALID_ARGS');
    expect(
      errorOf(run(<String, dynamic>{'action': 'explode'})),
      'INVALID_ACTION',
    );
  });

  /// 用户报告 #9：`steps[]` 原先只认显式引用，省略 value 直接报 "endian needs value"，
  /// 于是 `[{convert…},{endian, widthBytes:4}]` 这种最自然的写法走不通。
  group('steps 隐式接上一步（#9）', () {
    test('endian 省略 value 时接上一步的主输出，并透明回带 implicitFrom', () {
      final out = run(<String, dynamic>{
        'steps': [
          {'action': 'convert', 'value': '0x12345678', 'to': 'hex'},
          {'action': 'endian', 'widthBytes': 4},
        ],
      });
      expect(out['ok'], isTrue, reason: '$out');
      final steps = out['steps'] as List;
      final second = steps[1] as Map;
      expect(second['ok'], isTrue, reason: '第二步应成功而不是 "endian needs value"');
      expect(second['implicitFrom'], isNotNull,
          reason: '必须回带取值来源，不能猜哑谜');
      expect((second['implicitFrom'] as Map)['step'], 0);
      expect((second['implicitFrom'] as Map)['field'], isA<String>());
      expect(second['byteCount'], 4);
    });

    test('显式 value 优先，不被隐式覆盖', () {
      final out = run(<String, dynamic>{
        'steps': [
          {'action': 'convert', 'value': '0x11223344', 'to': 'hex'},
          {'action': 'endian', 'value': '0xaabbccdd', 'widthBytes': 4},
        ],
      });
      expect(out['ok'], isTrue, reason: '$out');
      final second = (out['steps'] as List)[1] as Map;
      expect(second['implicitFrom'], isNull, reason: '显式给了 value 就不该隐式注入');
      expect('${second['bigEndianHex']}', contains('aabbccdd'));
    });

    test('第一步没有上一步可接：仍按原语义报缺参', () {
      final out = run(<String, dynamic>{
        'steps': [
          {'action': 'endian', 'widthBytes': 4},
        ],
      });
      expect(out['ok'], isFalse);
      // 单步失败被包成 STEP_FAILED，原文在内层 step 的 message 里（别在顶层找）。
      expect(out['error'], 'STEP_FAILED');
      expect(out['failedStep'], 0);
      final first = (out['steps'] as List)[0] as Map;
      expect('${first['message']}', contains('endian needs value'));
    });
  });
}
