import BankRegExtra
import RegisterRootEntry
import RegisterChildEntry
import RegisterPageEntry
import RegisterCrossEntry
import RegisterResidualEntry
import RegisterPositionEntry

namespace Program.BankRegTerms
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankRegWire BankRegExtra BankWire
variable {xs : List SerializedAccSpec} {op : Op}

def field8 (bs : Bytes) := UInt8.ofNat (read bs 8 1)
def shard (bs : Bytes) := UInt16.ofNat (read bs 9 2)
def path (bs : Bytes) := UInt64.ofNat (read bs 9 8)
def page (bs : Bytes) := UInt64.ofNat (read bs 8 8)

def terms (op : Op) (bs : Bytes) : Bytes :=
  match op with
  | .root => RegisterRoot.ix (field8 bs) (shard bs)
  | .child => RegisterChild.ix (field8 bs) (path bs)
  | .page => RegisterPage.ix (page bs)
  | .cross => RegisterCross.ix
  | .position => RegisterPosition.ix
  | .residual => RegisterResidual.ix

theorem byteAt (bs : Bytes) (large : 8 < bs.length) :
    (bs.drop 8).take 1 = [field8 bs] := by
  have h : ((bs.drop 8).take 1).length = 1 := by simp [List.length_take];omega
  have r := Output.recover ((bs.drop 8).take 1)
  rw [h] at r
  exact r.2.symm

theorem tail64 (bs : Bytes) (n : Nat) (size : bs.length = n+8) :
    bs.drop n = encode 8 (UInt64.ofNat (read bs n 8)).toNat := by
  have h : (bs.drop n).length = 8 := by rw [List.length_drop,size];omega
  have eq := Output.recover (bs.drop n)
  rw [h] at eq
  simp only [Wire.read,List.take_of_length_le (Nat.le_of_eq h),UInt64.toNat_ofNat',
    Nat.mod_eq_of_lt (show Wire.decode (bs.drop n) < 2^64 from eq.1),eq.2]

theorem split (bs : Bytes) (large : 8 < bs.length) :
    bs = bs.take 8 ++ ([field8 bs] ++ bs.drop 9) := by
  rw [← byteAt bs large,show bs.drop 9 = (bs.drop 8).drop 1 by rw [List.drop_drop],
    List.take_append_drop,List.take_append_drop]

theorem form (bs : Bytes) (size : bs.length = BankRegWire.width op)
    (head : bs.take 8 = encode 8 (word op).toNat) : bs = terms op bs := by
  cases op
  · change bs.length = 11 at size
    have h : (bs.drop 9).length = 2 := by rw [List.length_drop,size]
    have eq := Output.recover (bs.drop 9)
    rw [h] at eq
    conv => lhs; rw [split bs (by omega),head]
    simp only [terms,RegisterRoot.ix,RegisterRoot.payload,shard,Wire.read,
      List.take_of_length_le (Nat.le_of_eq h),UInt16.toNat_ofNat',
      Nat.mod_eq_of_lt (show Wire.decode (bs.drop 9) < 2^16 from eq.1),eq.2]
    rfl
  · conv => lhs; rw [split bs (by change bs.length = 17 at size;omega),head,tail64 bs 9 size]
    rfl
  · conv => lhs; rw [← List.take_append_drop 8 bs,head,tail64 bs 8 size]
    rfl
  all_goals
    change bs.length = 8 at size
    rw [List.take_of_length_le (Nat.le_of_eq size)] at head
    exact head

abbrev args (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  Registry.arguments (message s p xs len)

theorem canonical (tag : Selector s p xs len op) (fits : Fits xs len op) :
    args s p xs len = terms op (args s p xs len) := by
  obtain ⟨_,arg⟩ := argument tag
  apply form
  · rw [args,arg,List.length_take,message,BankWire.length,Nat.min_eq_left fits.2]
  · have cap : 8 ≤ BankRegWire.width op := by cases op <;> decide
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

end Program.BankRegTerms
