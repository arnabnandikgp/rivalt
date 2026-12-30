import LaneStartChecked
import LaneEndEvents

namespace Program.LaneStartWire
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneStartRule
open Governance (asBytes field)
open FirmWriteRule (Runtime record cfgTag permission)
open MakerExitRequest (idBytes registrationSeeds marginSeeds marginTag)
open ProducerRegistration (rent allocated)

abbrev Find := Key → List Bytes → Option (Key × UInt8)
def selector : Bytes := [213,134,216,15,72,213,235,137]
def marketTag : Bytes := [219,190,213,55,0,227,198,154]

def terms (msg : Bytes) : Terms := ⟨read msg 8 8,read msg 16 8⟩

def capital (m b : Raw) : Capital :=
  ⟨read m.data 83 8,read m.data 99 2,read m.data 101 8,
    read b.data 60 8,read b.data 42 8,read b.data 68 8⟩

def positionSeeds (m k : Raw) : List Bytes :=
  [[105,115,111],asBytes m.account.key,field k 42 4,[0,0]]

def laneSeeds (r k : Raw) : List Bytes :=
  [[109,97,107,101,114,95,99,97,112],idBytes r,field k 42 4,[0,0]]

def bookSeeds (reg pos : Raw) : List Bytes :=
  [[98,111,111,107],field reg 46 32,asBytes pos.account.key]

def marketSeeds (k : Raw) : List Bytes := [[109,97,114,107,101,116],field k 42 4,[byte k 9]]

def headers (e : FirmRule.Env) (gov o cfg r m k b sys : Raw) : Bool :=
  gov.signer && o.signer && o.account.writable && record e cfg 42 cfgTag &&
  record e r 215 MakerExitRule.tag && m.account.writable && record e m 1698 marginTag &&
  record e k 83 marketTag && b.account.writable && record e b 76 LaneEndWire.budgetTag &&
  sys.account.key == 0 && sys.executable

def identities (e : FirmRule.Env) (gov o cfg r m k b producer code : Raw) : Bool :=
  permission e gov cfg && e.address (registrationSeeds r) == some r.account.key &&
  key r 46 == o.account.key && key r 78 == m.account.key &&
  key r 110 == producer.account.key && key r 142 == code.account.key &&
  byte r 8 == 7 && byte r 214 == 1 &&
  e.address (marginSeeds o r m) == some m.account.key && key m 42 == o.account.key &&
  byte m 8 == 7 && byte m 78 == 0 && byte m 79 == 1 && byte m 82 == 0 &&
  key m 10 == key r 14 && read m.data 150 4 ≤ 16 &&
  e.address (marketSeeds k) == some k.account.key && key k 10 == key m 10 && byte k 8 == 7 &&
  e.address (LaneEndWire.budgetSeeds b k) == some b.account.key &&
  byte b 8 == 7 && key b 10 == k.account.key

def published (find : Find) (pid : Key) (a : Raw) (n : Nat) (tag : Bytes) (seeds : List Bytes) :=
  !a.account.writable && !a.executable && a.account.program == pid &&
  a.data.length == n && a.data.take 8 == tag && byte a 8 == 1 &&
  find pid seeds == some (a.account.key,byte a 9)

def publications (find : Find) (r k pos book price : Raw) : Bool :=
  published find (key r 110) book 619 MakerRule.bookTag (bookSeeds r pos) &&
  published find (key r 110) price 82 MakerRule.priceTag (MakerInitRule.priceSeeds book) &&
  key book 10 == key r 46 && key book 42 == key r 14 && key book 74 == k.account.key &&
  key book 106 == pos.account.key && read book.data 138 4 == read r.data 10 4 &&
  key price 10 == book.account.key && 0 < read price.data 50 8 &&
  read price.data 42 8 == read book.data 182 8

def positionData (m k : Raw) (pb : UInt8) (amount : Nat) : Bytes :=
  LaneEndWire.isoTag ++ [7,pb] ++ asBytes m.account.key ++ [0,0,0] ++ encode 8 amount ++
  field k 42 4 ++ List.replicate 72 0 ++ encode 8 1 ++ List.replicate 20 0

def laneData (r k pos book price : Raw) (lb : UInt8) (lots : Nat) : Bytes :=
  FirmWriteRule.laneTag ++ [7,lb] ++ asBytes r.account.key ++ field k 42 4 ++
  asBytes pos.account.key ++ asBytes book.account.key ++ asBytes price.account.key ++
  encode 8 lots ++ encode 8 0 ++ encode 8 1 ++ encode 8 1 ++ List.replicate 16 0 ++ [1]

def logs (slot : UInt64) (m b pos lane : Raw) (y : LaneEndRule.State) :=
  [movement ⟨7,key m 10,slot,UInt64.ofNat y.marginSeq,2,key m 42,m.account.key,pos.account.key,
    UInt64.ofNat y.money.lane,UInt64.ofNat y.money.root,UInt64.ofNat y.money.lane⟩,
    LaneEndEvents.budgetEvent slot b m lane pos y]

end Program.LaneStartWire
