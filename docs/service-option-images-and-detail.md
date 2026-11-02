# 서비스·옵션 사진 여러 장과 옵션 상세 API

## 응답에 추가된 값

서비스와 옵션 응답에 `images`가 추가됐습니다. 기존 `imageUrl`은 **대표 사진(`images`의 첫 번째)** 으로 그대로 남아 있어서 기존 화면은 바꾸지 않아도 동작합니다.

```json
{
  "serviceId": 12,
  "imageUrl": "https://.../files/services/a.png",
  "images": [
    { "imageId": 31, "url": "https://.../a.png", "sortOrder": 0 },
    { "imageId": 32, "url": "https://.../b.png", "sortOrder": 1 }
  ],
  "options": [ { "optionId": 5, "imageUrl": "...", "images": [ ... ] } ]
}
```

- `sortOrder`가 작을수록 앞이고 0번이 대표 사진입니다. 사진이 없으면 `images`는 빈 배열, `imageUrl`은 `null`입니다.
- 서비스와 옵션은 각각 **최대 10장**, 파일 하나는 **10MB 이하**, 형식은 jpg, jpeg, png, webp, gif입니다.
- 한 요청에 여러 장을 올릴 때 요청 전체는 60MB까지입니다. 크기를 넘으면 413, 형식이나 장수가 맞지 않으면 400입니다.
- 여러 장을 올릴 때 하나라도 형식이 맞지 않으면 **하나도 저장하지 않습니다.**

## 등록하면서 사진 올리기 (한 번에)

기존 JSON 등록(`POST /api/services`, `POST /api/services/{id}/options`)은 그대로입니다. 사진도 함께 올리려면 같은 주소에 `multipart/form-data`로 보냅니다.

| 파트 | 내용 |
|---|---|
| `request` | 기존 등록 JSON. **파트의 Content-Type을 `application/json`으로 지정해야 합니다** |
| `images` | 이미지 파일, 같은 이름으로 여러 개 (없어도 됨) |

Flutter(`http`)에서는 이렇게 보냅니다.
```dart
final req = http.MultipartRequest('POST', Uri.parse('$base/services'))
  ..headers['Authorization'] = 'Bearer $token'
  ..files.add(http.MultipartFile.fromString('request', jsonEncode(body),
      contentType: MediaType('application', 'json')))
  ..files.addAll(photos.map((p) => http.MultipartFile.fromBytes('images', p.bytes, filename: p.name)));
```

## 사진 관리

서비스 사진은 `/api/services/{serviceId}/images`, 옵션 사진은 `/api/services/{serviceId}/options/{optionId}/images` 아래에 같은 모양으로 있습니다. 본인 서비스만 바꿀 수 있습니다(아니면 403).

| 동작 | 요청 | 응답 |
|---|---|---|
| 여러 장 추가 | `POST .../images` multipart, 파트 이름 `images` (여러 개, 이전 이름 `files`도 받음) | 서비스(또는 옵션) 전체. 기존 사진 뒤에 붙음 |
| 한 장 삭제 | `DELETE .../images/{imageId}` | 서비스(또는 옵션) 전체. 남은 사진 순서는 이어짐 |
| 순서 변경 | `PUT .../images/order` body `{ "imageIds": [32, 31, 33] }` | 서비스(또는 옵션) 전체. **맨 앞이 대표 사진** |

- 순서 변경의 `imageIds`는 **현재 등록된 사진 번호 전부**를 원하는 순서로 보내야 합니다. 빠지거나 중복되거나 모르는 번호가 있으면 400입니다.
- 사진을 지우거나 서비스·옵션을 삭제하면 저장된 파일도 함께 지워집니다.
- (기존) `POST .../image` 단일 업로드는 **대표 사진 한 장만 교체**하고 나머지는 그대로 둡니다. 사진이 없으면 새로 추가합니다.

## 옵션 상세: `GET /api/services/{serviceId}/options/{optionId}`

옵션 상세 페이지에 필요한 정보를 한 번에 줍니다. 로그인이 필요합니다(다른 조회 API와 같음). 서비스에 속하지 않은 옵션이면 404입니다.

```json
{
  "optionId": 5,
  "name": "객실A",
  "description": "...",
  "price": 200000,
  "priceUnit": "1박",
  "capacity": 10,
  "imageUrl": "https://.../a.png",
  "images": [ { "imageId": 51, "url": "...", "sortOrder": 0 } ],
  "service": {
    "serviceId": 12, "title": "가평 숲속 펜션", "description": "...", "region": "경기 가평",
    "category": "PENSION", "categoryLabel": "펜션",
    "imageUrl": "...", "images": [ ... ],
    "hostId": 7, "hostName": "홍길동", "averageRating": 4.6, "reviewCount": 18
  },
  "bookedPeriods": [ { "startDate": "2026-12-20", "endDate": "2026-12-21" } ],
  "otherOptions": [ { "optionId": 6, "name": "객실B", "price": 300000, "capacity": 6, "imageUrl": "..." } ]
}
```

- `priceUnit`: 가격이 무엇의 가격인지입니다(펜션 "1박", 전세버스 "1대", 식당 "1인", 워크숍·파티룸 "1일").
- `bookedPeriods`: 앞으로 1년 안에 이 옵션이 **이미 예약된 기간**(대기·확정 예약, 취소된 예약 제외)입니다. `endDate`는 마지막으로 점유하는 날(포함)이고, **숙박은 퇴실일을 점유하지 않으므로** 12/20~12/22 예약은 12/20~12/21로 나옵니다. 날짜 선택 화면에서 선택할 수 없는 날을 표시하는 데 쓰세요.
- `otherOptions`: 같은 서비스의 다른 옵션(상세 페이지에서 옵션을 바꿔 볼 수 있게).
- 서비스 목록과 상세(`GET /api/services`, `/{serviceId}`)에도 옵션별 `images`가 들어 있어, 옵션 목록 화면은 그대로 쓸 수 있습니다.

## 배포 시 참고

- DB 마이그레이션 V24가 `service_images`, `option_images` 테이블을 만들고, 기존에 올려 둔 사진(`image_url`)을 각각 0번(대표) 사진으로 옮깁니다. 기존 `image_url` 컬럼은 이전 버전으로 되돌릴 때를 대비해 지우지 않았고, 안정화된 뒤에 삭제합니다.
- 업로드 요청 크기 제한을 10MB에서 60MB로 올렸습니다(파일 하나는 계속 10MB). 앞단에 다른 프록시가 있다면 그 쪽 제한도 확인하세요.
- 로컬 디스크 저장소(`file.storage-type=local`)는 컨테이너를 다시 만들면 파일이 사라집니다. 운영에서 사진을 계속 쓰려면 볼륨(PVC)이나 S3를 사용해야 합니다.
