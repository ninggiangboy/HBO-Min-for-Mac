import Testing
@testable import HBOMinCore

@Test func timecodeAddsHoursOnlyWhenNeeded() {
    #expect(Timecode.string(0) == "0:00")
    #expect(Timecode.string(245.9) == "4:05")
    #expect(Timecode.string(3729) == "1:02:09")
    #expect(Timecode.string(-3) == "0:00")
    #expect(Timecode.string(.nan) == "0:00")
}

@Test func subtitlesMoveAboveABarThatCoversThem() throws {
    // A 16:9 picture in a 1280×800 view spans 40...760; a 110 point bar starts at 690.
    let line = try #require(SubtitleLift.linePercent(width: 1280, height: 800, pictureRatio: 16 / 9, barHeight: 110))
    #expect(line > 75 && line < 80)
}

@Test func subtitlesStayPutWhenTheBarIsBelowThePicture() {
    // Tall view: the bar sits in the black band under the picture.
    #expect(SubtitleLift.linePercent(width: 1000, height: 900, pictureRatio: 16 / 9, barHeight: 110) == nil)
    #expect(SubtitleLift.linePercent(width: 0, height: 0, pictureRatio: 16 / 9, barHeight: 110) == nil)
}

@Test func subtitlesNeverMoveAboveTheMiddle() {
    #expect(SubtitleLift.linePercent(width: 1600, height: 200, pictureRatio: 16 / 9, barHeight: 110) == 50)
}

@Test func subtitlesDrawnByTheAppStayOnThePictureAndAboveTheBar() {
    // The 720 point picture leaves a 40 point band under it.
    let hidden = SubtitleLift.overlay(width: 1280, height: 800, pictureRatio: 16 / 9, barHeight: nil)
    #expect(hidden.picture == 720 && hidden.bottom == 76)
    #expect(SubtitleLift.overlay(width: 1280, height: 800, pictureRatio: 16 / 9, barHeight: 140).bottom == 140)
    // A tall view already keeps them clear of the bar.
    #expect(SubtitleLift.overlay(width: 1600, height: 1300, pictureRatio: 16 / 9, barHeight: 140).bottom == 245)
    #expect(SubtitleLift.overlay(width: 0, height: 0, pictureRatio: 16 / 9, barHeight: nil).bottom == 0)
}
