package com.example.nanisini

import java.time.LocalDate

/**
 * 試験を決めた日（ホームの道のふもと、D-052）。
 * 検定名か試験日が変わった日を新しいふもとにする。どちらも同じで、前のふもとがある時はそのまま。
 */
fun journeyStartedOn(old: JourneyGoalModel, examName: String, examDate: String, today: LocalDate): String =
    if (old.startedOn.isNotEmpty() && old.examName == examName && old.examDate == examDate) old.startedOn
    else today.toString()
