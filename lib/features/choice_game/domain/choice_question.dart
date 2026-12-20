import "dart:math";

/// 兩個選擇題遊戲（聽音找物、看圖選名）。
enum ChoiceGameKind {
	/// 聽音找物：語音問「哪個是……」，從圖片選項中點出正確的。
	listen,

	/// 看圖選名：給一張圖，從寫著名稱的選項中點出正確的。
	read,
}

/// 一題選擇題：答案與打亂順序後的選項（含答案）。
class ChoiceQuestion<T> {
	const ChoiceQuestion({required this.answer, required this.options});

	final T answer;
	final List<T> options;

	bool isCorrect(T option) => option == answer;
}

/// 出一題：從 [distractorPool] 抽 `count - 1` 個誘答選項，和 [answer] 一起打亂。
///
/// 名稱（[nameOf]）跟答案一樣、或跟已選的誘答選項一樣的不會被選（例如「番茄」同時在
/// 水果與蔬菜裡），否則小朋友點了會聽到一樣的名稱卻被判錯。
/// 池子不夠時選項會少於 [count]（至少只有答案本身）。
ChoiceQuestion<T> buildChoiceQuestion<T>({
	required T answer,
	required Iterable<T> distractorPool,
	required int count,
	required Random random,
	required String Function(T item) nameOf,
}) {
	final List<T> pool = distractorPool.where((T e) => e != answer).toList()..shuffle(random);
	final Set<String> names = <String>{nameOf(answer)};
	final List<T> options = <T>[answer];
	for (final T e in pool) {
		if (options.length >= count) break;
		if (names.add(nameOf(e))) options.add(e);
	}
	options.shuffle(random);
	return ChoiceQuestion<T>(answer: answer, options: options);
}

/// 在 [min]～[max] 之間隨機取一個選項數。
int pickOptionCount(int min, int max, Random random) =>
		min >= max ? min : min + random.nextInt(max - min + 1);
