//
//  CardSettingsViewController.swift
//  TapCardCheckoutExample
//
//  Created by Osama Rabie on 07/09/2023.
//

import UIKit
import Eureka
import Card_iOS

protocol CardSettingsViewControllerDelegate {
    func updateConfig(config: [String:Any], cardNumber:String, cardExpiry:String)
}

class CardSettingsViewController: FormViewController {

    var config: [String:Any]?
    var delegate: CardSettingsViewControllerDelegate?
    var cardNumber:String = ""
    var cardExpiry:String = ""
    
    override func viewDidLoad() {
        super.viewDidLoad()

        // Do any additional setup after loading the view.
        form +++ Section("operator")
        // Shown only when keys.local.json has keys (Debug simulator builds)
        let savedKeys = LocalKeys.all
        if !savedKeys.isEmpty {
            form.last! <<< AlertRow<String>("savedKey"){ row in
                row.title = "Saved key"
                row.options = savedKeys.map { $0.name }
                row.value = savedKeys.first { $0.publicKey == (self.config! as NSDictionary).value(forKeyPath: "operator.publicKey") as? String }?.name
                row.onChange { row in
                    guard let key = savedKeys.first(where: { $0.name == row.value }) else { return }
                    self.update(dictionary: &self.config!, at: ["operator","publicKey"], with: key.publicKey)
                    if let keyRow = self.form.rowBy(tag: "operator.publicKey") as? TextRow {
                        keyRow.value = key.publicKey
                        keyRow.updateCell()
                    }
                    // The merchant the key belongs to
                    if let merchantId = key.merchantId, !merchantId.isEmpty {
                        self.update(dictionary: &self.config!, at: ["merchant","id"], with: merchantId)
                        if let merchantRow = self.form.rowBy(tag: "merchant.id") as? TextRow {
                            merchantRow.value = merchantId
                            merchantRow.updateCell()
                        }
                    }
                }
            }
        }
        form.last!
        <<< TextRow("operator.publicKey"){ row in
            row.title = "Tap public key"
            row.placeholder = "Enter your public key here"
            row.value = (config! as NSDictionary).value(forKeyPath: "operator.publicKey") as? String ?? "REPLACE_WITH_YOUR_KEY"
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["operator","publicKey"], with: row.value ?? "REPLACE_WITH_YOUR_KEY")
            }
        }
        
        form +++ Section("scope")
        <<< AlertRow<String>("scope"){ row in
            row.title = "Card scope"
            row.options = ["Token","AuthenticatedToken"]
            row.value = config?["scope"] as? String ?? "Token"
            row.onChange { row in
                self.config?["scope"] = row.value ?? "Token"
            }
        }
        
        
        form +++ Section("purpose")
        <<< AlertRow<String>("purpose"){ row in
            row.title = "Token purpose"
            row.options = ["CHARGE","AUTHORIZE","SAVE_TOKEN","SAVE_AUTHENTICATED_TOKEN"]
            row.value = config?["purpose"] as? String ?? "CHARGE"
            row.onChange { row in
                self.config?["purpose"] = row.value ?? "CHARGE"
            }
        }
        
        form +++ Section("transaction.paymentagreement")
        <<< TextRow("paymentagreement.id"){ row in
            row.title = "id"
            row.placeholder = "Enter paymentAgreement's id"
            
            row.value = (config! as NSDictionary).value(forKeyPath: "transaction.paymentAgreement.id") as? String ?? ""
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["transaction","paymentAgreement","id"], with: row.value ?? "")
            }
        }
        
        <<< TextRow("paymentagreement.contract"){ row in
            row.title = "contract.id"
            row.placeholder = "Enter contracts's id"
            
            row.value = (config! as NSDictionary).value(forKeyPath: "transaction.paymentAgreement.contract.id") as? String ?? ""
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["transaction","paymentAgreement","contract","id"], with: row.value ?? "")
            }
        }
        <<< optionalTextRow("transaction.id", title: "transaction id", path: ["transaction","id"])
        <<< optionalTextRow("transaction.mode", title: "transaction mode", path: ["transaction","mode"])
        <<< optionalTextRow("transaction.reference", title: "transaction reference", path: ["transaction","reference"])
        <<< optionalMetadataRow("transaction.metadata", title: "transaction metadata", path: ["transaction","metadata"])
        <<< optionalTextRow("transaction.intent.id", title: "intent.id", path: ["transaction","intent","id"])
        <<< optionalTextRow("transaction.cardHolderLogin.type", title: "cardHolderLogin.type", path: ["transaction","cardHolderLogin","type"])
        <<< optionalTextRow("transaction.cardHolderLogin.timestamp", title: "cardHolderLogin.timestamp", path: ["transaction","cardHolderLogin","timestamp"])
        
        
        form +++ Section("order")
        <<< IntRow("order.amount"){ row in
            row.title = "order amount"
            row.placeholder = "Enter order's amount"
            row.value = (config?["order"] as? [String:Any])?["amount"] as? Int ?? 1
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["order","amount"], with: row.value ?? 1)
            }
        }
        
        <<< AlertRow<String>("order.currency"){ row in
            row.title = "order currency"
            row.options = ["AED","BHD","EGP","EUR","GBP","KWD","OMR","QAR","SAR","USD"]
            row.value = (config! as NSDictionary).value(forKeyPath: "order.currency") as? String ?? "SAR"
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["order","currency"], with: row.value ?? "SAR")
            }
        }
        
        <<< TextRow("order.description"){ row in
            row.title = "order description"
            row.placeholder = "Enter order's description"
            
            row.value = (config! as NSDictionary).value(forKeyPath: "order.description") as? String ?? ""
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["order","description"], with: row.value ?? "")
            }
        }
        
        <<< TextRow("order.reference"){ row in
            row.title = "order reference"
            row.placeholder = "Enter order's reference"
            
            row.value = (config! as NSDictionary).value(forKeyPath: "order.reference") as? String ?? ""
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["order","reference"], with: row.value ?? "")
            }
        }
        <<< optionalMetadataRow("order.metadata", title: "order metadata", path: ["order","metadata"])
        
        form +++ Section("invoice")
        <<< TextRow("invoice.id"){ row in
            row.title = "Link to an invoice"
            row.placeholder = "Enter your invoice id"
            row.value = (config! as NSDictionary).value(forKeyPath: "invoice.id") as? String ?? ""
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["invoice","id"], with: row.value ?? "")
            }
        }
        
        form +++ Section("merchant")
        <<< TextRow("merchant.id"){ row in
            row.title = "Tap merchant id"
            row.placeholder = "Enter your tap merchnt id"
            row.value = (config! as NSDictionary).value(forKeyPath: "merchant.id") as? String ?? ""
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["merchant","id"], with: row.value ?? "")
            }
        }
        form +++ Section("customer")
       
       <<< TextRow("customer.id"){ row in
           row.title = "Customer id"
           row.placeholder = "Enter customer's id"
           row.value = (config! as NSDictionary).value(forKeyPath: "customer.id") as? String ?? ""
           row.onChange { row in
               self.update(dictionary: &self.config!, at: ["customer","id"], with: row.value ?? "")
           }
       }
        
        /*<<< TextRow("customer.first"){ row in
            row.title = "First name"
            row.placeholder = "Enter customer's first name"
            row.value = (config! as NSDictionary).value(forKeyPath: "customer.name.first") as? String ?? "Tap"
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["customer","name", "first"], with: row.value ?? "Tap")
            }
        }
        
        <<< TextRow("customer.middle"){ row in
            row.title = "Middle name"
            row.placeholder = "Enter customer's middle name"
            row.value = (config! as NSDictionary).value(forKeyPath: "customer.name.middle") as? String ?? ""
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["customer","name", "middle"], with: row.value ?? "")
            }
        }
        
        
        <<< TextRow("customer.last"){ row in
            row.title = "Last name"
            row.placeholder = "Enter customer's last name"
            row.value = (config! as NSDictionary).value(forKeyPath: "customer.name.last") as? String ?? ""
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["customer","name", "last"], with: row.value ?? "Payments")
            }
        }*/
        
        <<< TextRow("customer.nameOnCard"){ row in
            row.title = "Name on card"
            row.placeholder = "Enter card's name"
            row.value = (config! as NSDictionary).value(forKeyPath: "customer.name.last") as? String ?? "TAP PAYMENTS"
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["customer","nameOnCard"], with: row.value ?? "TAP PAYMENTS")
            }
        }
        
        <<< SwitchRow("customer.editable"){ row in
            row.title = "Editable"
            row.value = (config! as NSDictionary).value(forKeyPath: "customer.editable") as? Bool ?? true
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["customer","editable"], with: row.value ?? true)
            }
        }
        form.last! <<< customerNameLangRow()
        <<< customerNameRow("customer.name.first", title: "first name", key: "first")
        <<< customerNameRow("customer.name.middle", title: "middle name", key: "middle")
        <<< customerNameRow("customer.name.last", title: "last name", key: "last")
        <<< optionalTextRow("customer.contact.email", title: "contact email", path: ["customer","contact","email"])
        <<< optionalTextRow("customer.contact.phone.countryCode", title: "phone country code", path: ["customer","contact","phone","countryCode"])
        <<< optionalTextRow("customer.contact.phone.number", title: "phone number", path: ["customer","contact","phone","number"])
        
        
        form +++ Section("features")
        <<< SwitchRow("features.acceptanceBadge"){ row in
            row.title = "acceptanceBadge"
            row.value = (config! as NSDictionary).value(forKeyPath: "features.acceptanceBadge") as? Bool ?? true
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["features","acceptanceBadge"], with: row.value ?? true)
            }
        }
        <<< SwitchRow("features.alternativeCardInputs.scanner"){ row in
            row.title = "cardScanner"
            row.value = (config! as NSDictionary).value(forKeyPath: "features.alternativeCardInputs.cardScanner") as? Bool ?? false
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["features","alternativeCardInputs","cardScanner"], with: row.value ?? true)
            }
        }
        
        
        form +++ Section("features.customerCards")
        <<< SwitchRow("features.customerCards.saveCard"){ row in
            row.title = "customerCards.saveCard"
            row.value = (config! as NSDictionary).value(forKeyPath: "features.customerCards.saveCard") as? Bool ?? true
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["features","customerCards","saveCard"], with: row.value ?? true)
            }
        }
        <<< SwitchRow("features.customerCards.autoSaveCard"){ row in
            row.title = "customerCards.autoSaveCard"
            row.value = (config! as NSDictionary).value(forKeyPath: "features.customerCards.autoSaveCard") as? Bool ?? true
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["features","customerCards","autoSaveCard"], with: row.value ?? true)
            }
        }
        
        
        
        form +++ Section("acceptance")
        <<< MultipleSelectorRow<String>("acceptance.supportedSchemes"){ row in
            row.title = "supportedSchemes"
            row.options = ["AMEX","BENEFIT","MADA","MASTERCARD","MEEZA","OMANNET","VISA"]
            row.value = Set((config! as NSDictionary).value(forKeyPath: "acceptance.supportedSchemes") as? [String] ?? ["AMEX","MADA","MASTERCARD","VISA","OMANNET"])
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["acceptance","supportedSchemes"], with: Array(row.value ?? ["AMEX","MADA","MASTERCARD","VISA","OMANNET"]))
            }
        }
        
        <<< MultipleSelectorRow<String>("acceptance.supportedFundSource"){ row in
            row.title = "supportedFundSource"
            row.options = ["CREDIT","DEBIT"]
            row.value = Set((config! as NSDictionary).value(forKeyPath: "acceptance.supportedFundSource") as? [String] ?? ["DEBIT","CREDIT"])
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["acceptance","supportedFundSource"], with: Array(row.value ?? ["DEBIT","CREDIT"]))
            }
        }
        
        <<< MultipleSelectorRow<String>("acceptance.supportedPaymentAuthentications"){ row in
            row.title = "supportedPaymentAuthentications"
            row.options = ["3DS"]
            row.value = Set((config! as NSDictionary).value(forKeyPath: "acceptance.supportedPaymentAuthentications") as? [String] ?? ["3DS"])
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["acceptance","supportedPaymentAuthentications"], with: Array(row.value ?? ["3DS"]))
            }
        }
        
        <<< optionalMultiRow("acceptance.supportedRegions", title: "supportedRegions",
                             options: ["LOCAL","REGIONAL","GLOBAL"], path: ["acceptance","supportedRegions"])
        <<< optionalMultiRow("acceptance.supportedPaymentTypes", title: "supportedPaymentTypes",
                             options: ["CARD","DEVICE_WALLET","EXPRESS_CHECKOUT_WALLET","PASS_THRU_WALLET","STORED_VALUE_WALLET","CASH_WALLET","BNPL"],
                             path: ["acceptance","supportedPaymentTypes"])
        <<< TextRow("acceptance.supportedCountries"){ row in
            row.title = "supportedCountries"
            row.placeholder = "ISO codes, comma separated"
            row.value = ((self.config! as NSDictionary).value(forKeyPath: "acceptance.supportedCountries") as? [String])?.joined(separator: ",")
            row.onChange { row in
                let codes = (row.value ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).uppercased() }.filter { !$0.isEmpty }
                if codes.isEmpty { self.remove(at: ["acceptance","supportedCountries"]) }
                else { self.update(dictionary: &self.config!, at: ["acceptance","supportedCountries"], with: codes) }
            }
        }
        
        
        form +++ Section("fieldVisibility.card")
        <<< SwitchRow("fieldVisibility.card.cardHolder"){ row in
            row.title = "Card holder"
            row.value = (config! as NSDictionary).value(forKeyPath: "fieldVisibility.card.cardHolder") as? Bool ?? true
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["fieldVisibility","card","cardHolder"], with: row.value ?? true)
            }
        }
        <<< SwitchRow("fieldVisibility.card.cvv"){ row in
            row.title = "cvv"
            row.value = (config! as NSDictionary).value(forKeyPath: "fieldVisibility.card.cvv") as? Bool ?? true
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["fieldVisibility","card","cvv"], with: row.value ?? true)
            }
        }
        <<< SwitchRow("fieldVisibility.card.savedCardCVV"){ row in
            row.title = "savedCardCVV"
            row.value = (self.config! as NSDictionary).value(forKeyPath: "fieldVisibility.card.savedCardCVV") as? Bool ?? false
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["fieldVisibility","card","savedCardCVV"], with: row.value ?? false)
            }
        }
        
        
        form +++ Section("interface")
        <<< AlertRow<String>("interface.locale"){ row in
            row.title = "locale"
            row.options = ["en","ar","dynamic"]
            row.value = (config! as NSDictionary).value(forKeyPath: "interface.locale") as? String ?? "en"
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["interface","locale"], with: row.value ?? "en")
            }
        }
        <<< AlertRow<String>("interface.theme"){ row in
            row.title = "theme"
            row.options = ["light","dark","dynamic"]
            row.value = (config! as NSDictionary).value(forKeyPath: "interface.theme") as? String ?? "light"
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["interface","theme"], with: row.value ?? "light")
            }
        }
        
        <<< AlertRow<String>("interface.edges"){ row in
            row.title = "edges"
            row.options = ["straight","curved","circular"]
            row.value = (config! as NSDictionary).value(forKeyPath: "interface.edges") as? String ?? "curved"
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["interface","edges"], with: row.value ?? "curved")
            }
        }
        
        <<< AlertRow<String>("interface.cardDirection"){ row in
            row.title = "cardDirection"
            row.options = ["ltr","rtl","dynamic"]
            row.value = (config! as NSDictionary).value(forKeyPath: "interface.cardDirection") as? String ?? "dynamic"
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["interface","cardDirection"], with: row.value ?? "dynamic")
            }
        }
        
        <<< SwitchRow("interface.powered"){ row in
            row.title = "powered"
            row.value = (config! as NSDictionary).value(forKeyPath: "interface.powered") as? Bool ?? true
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["interface","powered"], with: row.value ?? true)
            }
        }
        
        
        <<< SwitchRow("interface.loader"){ row in
            row.title = "loader"
            row.value = (config! as NSDictionary).value(forKeyPath: "interface.loader") as? Bool ?? true
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["interface","loader"], with: row.value ?? true)
            }
        }
        
        <<< AlertRow<String>("interface.colorStyle"){ row in
            row.title = "colorStyle"
            row.options = ["colored","monochrome"]
            row.value = (config! as NSDictionary).value(forKeyPath: "interface.colorStyle") as? String ?? "colored"
            row.onChange { row in
                self.update(dictionary: &self.config!, at: ["interface","colorStyle"], with: row.value ?? "colored")
            }
        }
        
        form +++ Section("redirect & post")
        <<< optionalTextRow("redirect.url", title: "redirect.url", path: ["redirect","url"])
        <<< optionalTextRow("post.url", title: "post.url (webhook)", path: ["post","url"])
        
        form +++ Section("Prefill Card")
        <<< AlertRow<String>("card.number"){ row in
            row.title = "Card number"
            row.options = [""] + CardSettingsViewController.testCards.map { $0.label }
            row.value = ""
            row.onChange { row in
                guard let card = CardSettingsViewController.testCards.first(where: { $0.label == row.value }) else {
                    self.cardNumber = ""
                    return
                }
                self.cardNumber = card.number
                // A card that only works with its own expiry brings it along
                if let expiry = card.expiry {
                    self.cardExpiry = expiry
                }
            }
        }
        
        <<< AlertRow<String>("card.expiry"){ row in
            row.title = "Card expiry YEAR 2039"
            row.options = ["","01","02","03","04","05","06","07","08"]
            row.value = ""
            row.onChange { row in
                self.cardExpiry = row.value ?? ""
                if !self.cardExpiry.isEmpty {
                    self.cardExpiry = "\(self.cardExpiry)/39"
                }
            }
        }
        
        
        
        /*
       
        <<< EmailRow("customer.email"){ row in
            row.title = "Contact email"
            row.placeholder = "Enter customer's email"
            row.value = config?.customer?.contact?.email ?? "tap@tap.company"
            row.onChange { row in
                self.config?.customer?.contact?.email = row.value ?? "tap@tap.company"
            }
        }
        <<< PhoneRow("customer.countryCode"){ row in
            row.title = "Contact country code"
            row.value = config?.customer?.contact?.phone?.countryCode ?? "+965"
            row.onChange { row in
                self.config?.customer?.contact?.phone?.countryCode = row.value ?? "+965"
            }
        }
        <<< PhoneRow("customer.number"){ row in
            row.title = "Contact number"
            row.value = config?.customer?.contact?.phone?.number ?? "88888888"
            row.onChange { row in
                self.config?.customer?.contact?.phone?.number = row.value ?? "88888888"
            }
        }
        
        
        
        */
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        delegate?.updateConfig(config: config!, cardNumber: cardNumber, cardExpiry: cardExpiry)
    }
    
    /*
    // MARK: - Navigation

    // In a storyboard-based application, you will often want to do a little preparation before navigation
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        // Get the new view controller using segue.destination.
        // Pass the selected object to the new view controller.
    }
    */

    func update(dictionary dict: inout [String: Any], at keys: [String], with value: Any) {

        if keys.count < 2 {
            for key in keys { dict[key] = value }
            return
        }

        var levels: [[AnyHashable: Any]] = []

        for key in keys.dropLast() {
            if let lastLevel = levels.last {
                if let currentLevel = lastLevel[key] as? [AnyHashable: Any] {
                    levels.append(currentLevel)
                }
                else if lastLevel[key] != nil, levels.count + 1 != keys.count {
                    break
                } else { return }
            } else {
                if let firstLevel = dict[keys[0]] as? [AnyHashable : Any] {
                    levels.append(firstLevel )
                }
                else { return }
            }
        }

        if levels[levels.indices.last!][keys.last!] != nil {
            levels[levels.indices.last!][keys.last!] = value
        } else { return }

        for index in levels.indices.dropLast().reversed() {
            levels[index][keys[index + 1]] = levels[index + 1]
        }

        dict[keys[0]] = levels[0]
    }

}

// MARK: - Rows for keys that are only sent while they have a value
extension CardSettingsViewController {

    /// A text row for an optional key of the config. Cleared, the key is taken out of the config
    func optionalTextRow(_ tag:String, title:String, path:[String]) -> TextRow {
        return TextRow(tag) { row in
            row.title = title
            row.placeholder = "Optional"
            row.value = (self.config! as NSDictionary).value(forKeyPath: path.joined(separator: ".")) as? String
            row.onChange { row in
                if let value = row.value, !value.isEmpty {
                    self.update(dictionary: &self.config!, at: path, with: value)
                } else {
                    self.remove(at: path)
                }
            }
        }
    }

    /// A multiple choice row for an optional list in the config. Nothing chosen, the key is taken out
    func optionalMultiRow(_ tag:String, title:String, options:[String], path:[String]) -> MultipleSelectorRow<String> {
        return MultipleSelectorRow<String>(tag) { row in
            row.title = title
            row.options = options
            row.value = Set((self.config! as NSDictionary).value(forKeyPath: path.joined(separator: ".")) as? [String] ?? [])
            row.onChange { row in
                if let chosen = row.value, !chosen.isEmpty {
                    self.update(dictionary: &self.config!, at: path, with: Array(chosen))
                } else {
                    self.remove(at: path)
                }
            }
        }
    }

    /// Takes a key out of the config, however deep it is
    func remove(at path:[String]) {
        func strip(_ dict:[String:Any], _ path:ArraySlice<String>) -> [String:Any] {
            var dict = dict
            guard let first = path.first else { return dict }
            if path.count == 1 {
                dict.removeValue(forKey: first)
            } else if let child = dict[first] as? [String:Any] {
                dict[first] = strip(child, path.dropFirst())
            }
            return dict
        }
        config = strip(config ?? [:], path[...])
    }
}

// MARK: - Rows for the schema's maps and the customer's name
extension CardSettingsViewController {

    /// A row for a map of strings, typed as json, ex `{"key":"value"}`. Cleared, the key is taken out
    /// of the config. Anything that is not a map of strings is refused and shown in red
    func optionalMetadataRow(_ tag:String, title:String, path:[String]) -> TextRow {
        return TextRow(tag) { row in
            row.title = title
            row.placeholder = "{\"key\":\"value\"}"
            if let map = (self.config! as NSDictionary).value(forKeyPath: path.joined(separator: ".")) as? [String:String],
               let data = try? JSONSerialization.data(withJSONObject: map, options: [.sortedKeys]) {
                row.value = String(data: data, encoding: .utf8)
            }
            row.onChange { row in
                guard let text = row.value, !text.isEmpty else {
                    self.remove(at: path)
                    return
                }
                if let data = text.data(using: .utf8),
                   let map = try? JSONSerialization.jsonObject(with: data) as? [String:String] {
                    self.update(dictionary: &self.config!, at: path, with: map)
                }
            }
            row.cellUpdate { cell, row in
                // Red until it reads as a map of strings
                var valid = true
                if let text = row.value, !text.isEmpty {
                    valid = (text.data(using: .utf8).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String:String] }) != nil
                }
                cell.titleLabel?.textColor = valid ? .label : .red
            }
        }
    }

    /// The first name of the customer, `customer.name[0]`, which is where the schema keeps it
    private var firstCustomerName:[String:Any] {
        let names = (config?["customer"] as? [String:Any])?["name"] as? [[String:Any]]
        return names?.first ?? [:]
    }

    /// Writes one key of `customer.name[0]`, taking it out when empty
    private func setCustomerName(_ key:String, to value:String?) {
        var name = firstCustomerName
        if let value, !value.isEmpty { name[key] = value } else { name.removeValue(forKey: key) }
        var customer = config?["customer"] as? [String:Any] ?? [:]
        customer["name"] = name.isEmpty ? nil : [name]
        config?["customer"] = customer
    }

    /// `first`, `middle` or `last` of the customer's name
    func customerNameRow(_ tag:String, title:String, key:String) -> TextRow {
        return TextRow(tag) { row in
            row.title = title
            row.placeholder = key == "middle" ? "Optional" : "Required by the schema when a name is sent"
            row.value = self.firstCustomerName[key] as? String
            row.onChange { row in self.setCustomerName(key, to: row.value) }
        }
    }

    /// The language the customer's name is written in
    func customerNameLangRow() -> AlertRow<String> {
        return AlertRow<String>("customer.name.lang") { row in
            row.title = "name language"
            row.options = ["en","ar","dynamic"]
            row.value = self.firstCustomerName["lang"] as? String
            row.onChange { row in self.setCustomerName("lang", to: row.value) }
        }
    }
}


// MARK: - Sandbox test cards for the pre-fill
extension CardSettingsViewController {

    /// A sandbox card the Options screen can type into the form
    struct TestCard {
        let label: String
        let number: String
        /// `MM/YY`, for cards that only work with their own expiry. Nil uses the expiry row
        let expiry: String?
    }

    /// The passkey cards come with their CVV and the OTP their 3ds page asks for in the label,
    /// since the form only pre-fills the number and the expiry
    static let testCards: [TestCard] = [
        .init(label: "Visa passkey 0000000000000001 · CVV *** · OTP ***", number: "0000000000000001", expiry: "12/27"),
        .init(label: "Visa passkey 0000000000000002 · CVV *** · OTP ***", number: "0000000000000002", expiry: "12/27"),
        .init(label: "Visa passkey 0000000000000003 · CVV *** · OTP ***", number: "0000000000000003", expiry: "12/27"),
        .init(label: "MC passkey 0000000000000004 · CVV *** · OTP ***", number: "0000000000000004", expiry: "12/30"),
        .init(label: "MC passkey 0000000000000005 · CVV *** · OTP ***", number: "0000000000000005", expiry: "12/30"),
        .init(label: "4242424242424242", number: "4242424242424242", expiry: nil),
        .init(label: "5123450000000008", number: "5123450000000008", expiry: nil),
        .init(label: "4508750015741019 (3ds challenge)", number: "4508750015741019", expiry: nil),
        .init(label: "4440000009900010", number: "4440000009900010", expiry: nil),
        .init(label: "5506900140100107", number: "5506900140100107", expiry: nil),
        .init(label: "4111 1111 1111 1111", number: "4111111111111111", expiry: nil),
        .init(label: "4242424 (incomplete)", number: "4242424", expiry: nil),
        .init(label: "4242 (incomplete)", number: "4242", expiry: nil),
    ]
}
