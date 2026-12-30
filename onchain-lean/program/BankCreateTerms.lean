import BankProtocolSigned
import CreateMarginEntry
import CreateSign
import CreateIso
import CreateLayout
import CreateGrant
import CreateListHost
import CreateDomainHost
import FundReportInput

namespace Program.BankCreateTerms
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankWire
variable {op : Op}

abbrev args (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  Creation.arguments (message s p xs len)

def u8 (xs : Bytes) (i : Nat) := UInt8.ofNat (read xs i 1)
def u16 (xs : Bytes) (i : Nat) := UInt16.ofNat (read xs i 2)
def u32 (xs : Bytes) (i : Nat) := UInt32.ofNat (read xs i 4)
def u64 (xs : Bytes) (i : Nat) := UInt64.ofNat (read xs i 8)

def terms (op : Op) (bs : Bytes) : Bytes :=
  match op with
  | .protocol => CreateProtocol.ix
  | .margin => CreateMargin.ix (u32 bs 8) (u8 bs 12)
  | .isolated => CreateIso.ix (u16 bs 8)
  | .layout => CreateLayout.ix (u64 bs 8) (u16 bs 16) (u64 bs 18)
  | .signing => CreateSign.ix (FundReportInput.key32 bs 8)
  | .grant => CreateGrant.ix (u8 bs 8) (FundReportInput.key32 bs 9) (u64 bs 41)
  | .listing => CreateListHost.ix (u32 bs 8) (u8 bs 12)
  | .domain => CreateDomainHost.ix (u16 bs 8)

theorem extract (bs : Bytes) (i n : Nat) (room : i+n ≤ bs.length) :
    bs.take i ++ encode n (read bs i n) = bs.take (i+n) := by
  have eq := (Output.recover ((bs.drop i).take n)).2
  have size : ((bs.drop i).take n).length = n := by
    simp only [List.length_take,List.length_drop];omega
  rw [size] at eq
  rw [Wire.read,eq,List.take_add]

theorem form (bs : Bytes) (size : bs.length = BankCreateWire.width op)
    (head : bs.take 8 = encode 8 (BankCreateWire.word op).toNat) : bs = terms op bs := by
  have byte (i : Nat) : [u8 bs i] = encode 1 (read bs i 1) := rfl
  have two (i : Nat) : (u16 bs i).toNat = read bs i 2 := by
    rw [u16,UInt16.toNat_ofNat',Nat.mod_eq_of_lt (show read bs i 2 < 2^16 from OwnerDelegate.readBound ..)]
  have four (i : Nat) : (u32 bs i).toNat = read bs i 4 := by
    rw [u32,UInt32.toNat_ofNat',Nat.mod_eq_of_lt (show read bs i 4 < 2^32 from OwnerDelegate.readBound ..)]
  have eight (i : Nat) : (u64 bs i).toNat = read bs i 8 := by
    rw [u64,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (show read bs i 8 < 2^64 from OwnerDelegate.readBound ..)]
  have key (i : Nat) : asBytes (FundReportInput.key32 bs i) = encode 32 (read bs i 32) := by
    rw [asBytes,FundReportInput.recover]
  cases op
  · exact (List.take_of_length_le (Nat.le_of_eq size)).symm.trans head
  case' margin =>
    change bs.take 8 = CreateMargin.tag at head
    change bs.length = 13 at size
  case' isolated =>
    change bs.take 8 = CreateIso.tag at head
    change bs.length = 10 at size
  case' layout =>
    change bs.take 8 = CreateLayout.tag at head
    change bs.length = 26 at size
  case' signing =>
    change bs.take 8 = CreateSign.tag at head
    change bs.length = 40 at size
  case' grant =>
    change bs.take 8 = CreateGrant.selector at head
    change bs.length = 49 at size
  case' listing =>
    change bs.take 8 = CreateListHost.tag at head
    change bs.length = 13 at size
  case' domain =>
    change bs.take 8 = CreateDomainHost.tag at head
    change bs.length = 10 at size

  all_goals
    simp only [terms,CreateMargin.ix,CreateIso.ix,CreateLayout.ix,CreateSign.ix,CreateGrant.ix,
      CreateListHost.ix,CreateDomainHost.ix,CreateMarginStore.fields,CreateListGate.payload,
      CreateLayoutStore.terms,← head,byte,two,four,eight,key,← List.append_assoc]
    repeat' rw [extract _ _ _ (by omega)]
    exact (List.take_of_length_le (by omega)).symm

theorem canonical (tag : Selector s p xs len op) (fits : Fits xs len op) :
    args s p xs len = terms op (args s p xs len) := by
  obtain ⟨_,arg⟩ := argument tag
  apply form
  · rw [args,arg,List.length_take,BankWire.message,BankWire.length,Nat.min_eq_left fits.2]
  · have cap : 8 ≤ BankCreateWire.width op := by cases op <;> decide
    rw [args,arg,List.take_take,Nat.min_eq_left cap]
    exact tag

theorem payload (h : BankObserved.Input s p xs len) (tag : Selector s p xs len op)
    (fits : Fits xs len op) :
    BytesAt s (OwnerPair.message p xs) (terms op (args s p xs len)) := by
  rw [← canonical tag fits,args,(argument tag).2]
  have im := (BankLayout.instruction h.wire h.low).2.1
  have bound := im.fits
  refine ⟨by rw [List.length_take];omega,?_⟩
  intro i hi
  rw [List.getElem_take]
  exact im.data i (by rw [List.length_take] at hi;omega)

end Program.BankCreateTerms
