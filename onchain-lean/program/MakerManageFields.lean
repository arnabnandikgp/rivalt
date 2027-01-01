import MakerManageRule
import MakerShapeWire
import MakerInitEmit
import MakerQuoteRule

namespace Program.MakerManageFields
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}
open MakerManageRule

structure Image (book : Raw) (msg : Bytes) (out : Raw) : Prop where
  size : out.data.length = book.data.length
  prefixBytes : out.data.take 142 = book.data.take 142
  terms : part out.data 142 40 = part msg 445 40
  generation : part out.data 182 8 = epoch book
  shape : part out.data 190 429 = part msg 16 429
  suffix : out.data.drop 619 = book.data.drop 619

theorem fields (size : 619 ≤ book.data.length) (len : 485 ≤ msg.length) :
    Image book msg (changed book msg) := by
  let x := book.data.take 142
  let y := part msg 445 40
  let z := epoch book
  let shape := part msg 16 429
  let extra := book.data.drop 619
  have a : x.length = 142 := by simp [x];omega
  have b : y.length = 40 := by simp [y,part];omega
  have c : z.length = 8 := width ..
  have d : shape.length = 429 := by simp [shape,part];omega
  have ab : (x ++ y).length = 182 := by rw [List.length_append,a,b]
  have abc : (x ++ y ++ z).length = 190 := by rw [List.length_append,ab,c]
  have all : (x ++ y ++ z ++ shape).length = 619 := by rw [List.length_append,abc,d]
  have eq : (changed book msg).data = x ++ y ++ z ++ shape ++ extra := rfl
  constructor <;> rw [eq]
  · rw [List.length_append,all,List.length_drop];omega
  · simp only [List.append_assoc]
    exact List.take_left' a
  · unfold part
    rw [List.append_assoc _ _ extra,List.append_assoc _ z,List.append_assoc _ y,
      List.drop_left' a,List.take_left' b]
    rfl
  · unfold part
    rw [List.append_assoc _ _ extra,List.append_assoc _ z,List.drop_left' ab,List.take_left' c]
  · unfold part
    rw [List.append_assoc _ _ extra,List.drop_left' abc,List.take_left' d]
    rfl
  · exact List.drop_left' all

variable (h : Image book msg out)
include h

theorem prefixField (i n : Nat) (bound : i+n ≤ 142) :
    part out.data i n = part book.data i n := by
  have eq := congrArg (fun raw => part raw i n) h.prefixBytes
  simp only [part,List.drop_take,List.take_take,Nat.min_eq_left (by omega : n ≤ 142-i)] at eq
  exact eq

theorem payload :
    MakerInitEvent.body book out.data = configured book msg := by
  rw [MakerInitEvent.body,configured,prefixField h 42 96 (by decide),prefixField h 10 32 (by decide),
    h.generation,h.terms,h.shape]
  rfl

theorem generation (ok : valid e book msg) :
    Wire.read out.data 182 8 = Wire.read book.data 182 8+1 := by
  have eq := congrArg Wire.decode h.generation
  have good := (admitted ok).2.2.2
  rw [epoch,roundTrip _ _ good] at eq
  have bound : Wire.read book.data 182 8 < 2^64 := OwnerDelegate.readBound _ _ _
  simp only [word,UInt64.toNat_ofNat',Nat.mod_eq_of_lt bound] at eq
  exact eq

theorem checked (size : 619 ≤ book.data.length) (ok : valid e book msg) :
    MakerShape.Valid out.data 190 := by
  have valid := (admitted ok).2.1
  exact (MakerShapeWire.valid (k := 16) (l := 190) h.shape.symm valid.1
    (by rw [h.size];exact size)).mp valid

theorem oldPrice (ok : valid e book msg) (price : Raw)
    (old : Wire.read price.data 42 8 = Wire.read book.data 182 8)
    (runtime : MakerRule.Env) (request : Bytes) :
    MakerQuoteRule.live runtime request out price = false := by
  have step := generation h ok
  have stale : Wire.read price.data 42 8 ≠ Wire.read out.data 182 8 := by omega
  simp [MakerQuoteRule.live,stale]

end Program.MakerManageFields
