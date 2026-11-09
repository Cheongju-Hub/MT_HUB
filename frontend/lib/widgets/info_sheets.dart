import 'package:flutter/material.dart';
import '../core/theme.dart';

// 이용약관·개인정보 처리방침·자주 묻는 질문 — 마이페이지와 홈 바닥글이 같은 내용을 연다

const kTermsText =
    '제1조 (목적)\n이 약관은 SPACE HUB가 제공하는 역매칭 서비스(이용자가 조건을 올리면 사업자가 가격을 제안하는 서비스)의 이용 조건과 절차를 정합니다.\n\n'
    '제2조 (서비스)\n이용자는 펜션, 식당, 전세버스, 워크숍, 파티룸 조건을 올리고 사업자의 제안을 비교해 수락할 수 있습니다.\n\n'
    '제3조 (예약과 결제)\n제안을 수락하면 예약이 생성되며, 결제는 앱에서 진행합니다. 사업자의 서비스를 바로 예약할 수도 있습니다.\n\n'
    // 서버 RefundPolicy 기본값과 같다 — 결제 화면 동의 문구(checkout_page)와 함께 고친다
    '제4조 (취소와 환불)\n이용자가 취소하면 이용일까지 남은 날에 따라 환불합니다: 7일 전까지 전액, 3~6일 전 70%, 1~2일 전 50%, 당일 0%. 사업자가 취소하면 전액 환불합니다. 이용일이 지난 예약은 취소할 수 없습니다.\n\n'
    '제5조 (이용자의 의무)\n이용자는 정확한 조건을 입력해야 하며, 타인의 정보를 도용해서는 안 됩니다.';

const kPrivacyText =
    '수집 항목\n이름, 이메일, 연락처, 서비스 이용 기록\n\n'
    '이용 목적\n회원 식별, 요청과 제안 중개, 예약과 결제 처리, 알림 발송\n\n'
    '보유 기간\n회원 탈퇴 시까지 보관하며, 관계 법령에 따라 필요한 정보는 해당 기간 동안 보관합니다.\n\n'
    '제공\n예약이 확정되면 예약 확인을 위해 이름·연락처·예약 정보를 해당 사업자에게 제공합니다.';

const kFaqs = [
  ['역매칭 서비스가 뭐예요?', '내 조건(인원, 날짜, 예산)을 올리면 사장님들이 가격을 먼저 제안하는 서비스예요. 마음에 드는 제안만 골라 수락하면 돼요.'],
  ['제안은 얼마나 걸려 도착하나요?', '요청을 올리면 바로 사장님들의 요청 보드에 보이고, 관련 키워드를 등록한 사장님에게는 알림이 가요. 제안이 오면 알림과 탐색 > 내 요청에서 확인할 수 있어요.'],
  ['수락하기 전에 사장님께 물어볼 수 있나요?', '네. 제안이 오면 그 사장님과의 채팅방이 생겨요. 채팅 탭에서 궁금한 점을 묻고 제안서를 다시 볼 수 있어요.'],
  ['제안을 수락하면 어떻게 되나요?', '예약이 만들어지고, 결제는 마이페이지 > 예약 내역에서 할 수 있어요. 세부 일정은 채팅으로 조율하면 돼요.'],
  ['AI 픽은 뭐예요?', '말하듯 조건을 적으면 맞는 서비스를 찾아 주고, 고른 사장님들에게 한 번에 알림을 보내요.'],
  ['취소하면 환불되나요?', '이용일 7일 전까지는 전액, 3~6일 전 70%, 1~2일 전 50%를 환불하고 당일 취소는 환불되지 않아요. 취소하기 전에 환불 예정 금액을 보여드려요.'],
  ['사장님으로 활동하려면요?', '마이페이지 > 내 서비스 관리에서 서비스와 옵션을 등록하면, 요청 보드에서 내 서비스에 맞는 요청을 보고 견적을 보낼 수 있어요.'],
  ['요청을 수정하거나 취소할 수 있나요?', '제안을 수락하기 전에는 탐색 > 내 요청에서 글을 열어 수정하거나 마감할 수 있어요.'],
  ['결제는 어떻게 하나요?', '제안을 수락하면 바로 결제 화면으로 이어져요. 나중에 하려면 홈의 진행 중 카드나 마이페이지 > 예약 내역에서 결제하기를 누르면 돼요. 결제가 끝나면 결제완료 표시가 붙어요.'],
];

/// 제목과 내용이 있는 아래 시트 (화면 높이의 80%까지, 넘치면 스크롤)
void showInfoSheet(BuildContext context, {required String title, required Widget child, bool keyboard = false}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: keyboard ? MediaQuery.of(ctx).viewInsets.bottom : 0),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
        decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        // 투명 Material — 자주 묻는 질문의 펼침 항목(ListTile)을 누를 때 물결 효과가 배경에 가려지지 않게
        child: Material(
          type: MaterialType.transparency,
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 18),
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark)),
            const SizedBox(height: 14),
            Flexible(child: SingleChildScrollView(child: child)),
          ],
          ),
        ),
      ),
    ),
  );
}

void showTextSheet(BuildContext context, String title, String body) {
  showInfoSheet(
    context,
    title: title,
    child: Text(body, style: const TextStyle(fontSize: 13, height: 1.7, color: AppColors.mid, fontWeight: FontWeight.w400)),
  );
}

void showFaqSheet(BuildContext context) {
  showInfoSheet(
    context,
    title: '자주 묻는 질문',
    child: Column(
      children: kFaqs.map((f) => Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 14),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: Text(f[0], style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.dark)),
              children: [Text(f[1], style: const TextStyle(fontSize: 13, height: 1.6, color: AppColors.mid, fontWeight: FontWeight.w400))],
            ),
          )).toList(),
    ),
  );
}
