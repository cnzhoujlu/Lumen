import WidgetKit
import SwiftUI

@main
struct LumenWidgetsBundle: WidgetBundle {
    var body: some Widget {
        CountdownWidget()
        LumenAgendaWidget()
        LumenSmartWidget()
        CountdownLiveActivity()
    }
}
