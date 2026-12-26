import QtQuick
import QtQuick.Controls
ApplicationWindow { visible: true; width: 400; height: 300; title: "Test Qt"
  Column { Button { text: "Save"; onClicked: console.log("save") } CheckBox { text: "Wrap lines"; onToggled: console.log("wrap " + checked) } TextField { placeholderText: "Your name" } } }
