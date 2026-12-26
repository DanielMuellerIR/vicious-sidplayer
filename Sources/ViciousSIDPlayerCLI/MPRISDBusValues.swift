#if os(Linux)
    import CDBus
    import ViciousSIDPlayerCore

    // Die C-Makros für die Typcodes stehen dem Swift-Clang-Importer nicht zur Verfügung.
    private let dbusTypeString = Int32(UInt8(ascii: "s"))
    private let dbusTypeObjectPath = Int32(UInt8(ascii: "o"))
    private let dbusTypeBoolean = Int32(UInt8(ascii: "b"))
    private let dbusTypeDouble = Int32(UInt8(ascii: "d"))
    private let dbusTypeInt64 = Int32(UInt8(ascii: "x"))
    private let dbusTypeVariant = Int32(UInt8(ascii: "v"))
    private let dbusTypeArray = Int32(UInt8(ascii: "a"))
    private let dbusTypeDictEntry = Int32(UInt8(ascii: "e"))

    // Swift 6.2 läuft beim Ableiten von Sendable für die rekursiven
    // Metadaten unter Linux in einen Zirkelbezug. Das Array kapselt die Rekursion.
    enum MPRISValue: Sendable {
        case boolean(Bool)
        case string(String)
        /// Ein Objektpfad. Auf dem Draht ein String, aber mit eigenem Typ 'o' und
        /// strengeren Regeln (nur A–Z, a–z, 0–9, `_` und `/`).
        case objectPath(String)
        case double(Double)
        case int64(Int64)
        case stringArray([String])
        /// a{sv} — die „Landkarte" aus String-Schluesseln auf beliebige Werte, in der
        /// MPRIS2 die Metadaten transportiert. Bewusst ein Array aus Paaren statt
        /// eines Dictionary: so bleibt die Reihenfolge stabil und damit die Ausgabe
        /// reproduzierbar.
        case dictionary([(String, MPRISValue)])

        /// Die D-Bus-Signatur dieses Wertes.
        var signature: String {
            switch self {
            case .boolean: return "b"
            case .string: return "s"
            case .objectPath: return "o"
            case .double: return "d"
            case .int64: return "x"
            case .stringArray: return "as"
            case .dictionary: return "a{sv}"
            }
        }
    }

    enum MPRISDBusValues {
        static func readString(_ iter: inout DBusMessageIter) -> String? {
            guard dbus_message_iter_get_arg_type(&iter) == dbusTypeString else {
                return nil
            }
            // Der Zeiger gehört der Nachricht; String(cString:) kopiert den Text.
            var raw: UnsafePointer<CChar>?
            dbus_message_iter_get_basic(&iter, &raw)
            guard let raw else { return nil }
            return String(cString: raw)
        }

        // libdbus erwartet beim String die Adresse des C-String-Zeigers.
        private static func appendString(_ text: String, type: Int32, to iter: inout DBusMessageIter) {
            text.withCString { raw in
                var pointer: UnsafePointer<CChar>? = raw
                _ = dbus_message_iter_append_basic(&iter, type, &pointer)
            }
        }

        /// Haengt einen Wert in seiner natuerlichen Form an (ohne Variante drumherum).
        static func append(_ value: MPRISValue, to iter: inout DBusMessageIter) {
            switch value {
            case .boolean(let flag):
                // D-Bus kennt keinen 1-Byte-Bool: Ein Boolean ist auf dem Draht ein
                // 32-Bit-Wort, das nur 0 oder 1 sein darf. `dbus_bool_t` ist genau das.
                var raw = dbus_bool_t(flag ? 1 : 0)
                _ = dbus_message_iter_append_basic(&iter, dbusTypeBoolean, &raw)

            case .string(let text):
                appendString(text, type: dbusTypeString, to: &iter)

            case .objectPath(let path):
                appendString(path, type: dbusTypeObjectPath, to: &iter)

            case .double(let number):
                var raw = number
                _ = dbus_message_iter_append_basic(&iter, dbusTypeDouble, &raw)

            case .int64(let number):
                var raw = number
                _ = dbus_message_iter_append_basic(&iter, dbusTypeInt64, &raw)

            case .stringArray(let items):
                var array = DBusMessageIter()
                _ = dbus_message_iter_open_container(&iter, dbusTypeArray, "s", &array)
                for item in items {
                    appendString(item, type: dbusTypeString, to: &array)
                }
                _ = dbus_message_iter_close_container(&iter, &array)

            case .dictionary(let entries):
                // DICT_ENTRY erhält die Signatur vom Array. Eine eigene löst eine libdbus-Assertion aus.
                var array = DBusMessageIter()
                _ = dbus_message_iter_open_container(&iter, dbusTypeArray, "{sv}", &array)
                for (key, entryValue) in entries {
                    var entry = DBusMessageIter()
                    _ = dbus_message_iter_open_container(&array, dbusTypeDictEntry, nil, &entry)
                    appendString(key, type: dbusTypeString, to: &entry)
                    appendVariant(entryValue, to: &entry)
                    _ = dbus_message_iter_close_container(&array, &entry)
                }
                _ = dbus_message_iter_close_container(&iter, &array)
            }
        }

        static func appendVariant(_ value: MPRISValue, to iter: inout DBusMessageIter) {
            var variant = DBusMessageIter()
            _ = dbus_message_iter_open_container(&iter, dbusTypeVariant, value.signature, &variant)
            append(value, to: &variant)
            _ = dbus_message_iter_close_container(&iter, &variant)
        }

        /// Holt den Klartext aus einem `DBusError`.
        static func text(of error: inout DBusError) -> String {
            guard dbus_error_is_set(&error) != 0, let message = error.message else {
                return CoreLocalization.string("kein Grund angegeben")
            }
            return String(cString: message)
        }
    }
#endif
