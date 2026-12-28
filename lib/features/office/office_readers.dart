import 'docx_reader.dart';
import 'old/doc_reader.dart';
import 'old/ppt_reader.dart';
import 'old/xls_reader.dart';
import 'open/odp_reader.dart';
import 'open/ods_reader.dart';
import 'open/odt_reader.dart';
import 'open/rtf_reader.dart';
import 'pptx_reader.dart';
import 'xlsx/workbook.dart';
import 'xlsx/xlsx_reader.dart';

typedef OfficeRead<T> = Future<T> Function(String path);

/// The reader for each file ending. Only the newest formats can be changed.
const sheetReaders = <String, OfficeRead<Workbook>>{
  'xlsx': readXlsx, 'xlsm': readXlsx, 'xltx': readXlsx, 'xltm': readXlsx, //
  'xls': readXls, 'xlt': readXls, 'ods': readOds, 'ots': readOds,
};

const slideReaders = <String, OfficeRead<List<Slide>>>{
  'pptx': readPptx, 'pptm': readPptx, 'ppsx': readPptx, 'potx': readPptx, //
  'ppt': readPpt, 'pps': readPpt, 'pot': readPpt, 'odp': readOdp,
  'otp': readOdp,
};

const textReaders = <String, OfficeRead<List<DocBlock>>>{
  'docx': readDocx, 'docm': readDocx, 'dotx': readDocx, 'dotm': readDocx, //
  'doc': readDoc, 'dot': readDoc, 'odt': readOdt, 'ott': readOdt,
  'rtf': readRtf,
};
