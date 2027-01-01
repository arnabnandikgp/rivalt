import FillCandidate
import RestingRows
import RouteRule

namespace Program.FillCandidateRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PackedBytes (atOffset)
open FillCandidate (agrees signed)
variable {s t : SvmState} {p a b c d lots : Ptr} {id : UInt32} {msg : Bytes}
variable {i : Nat} {menu live exact : Bool}

def Epochs (msg : Bytes) (i : Nat) (a b c d : Ptr) :=
  Wire.read msg (i+4) 8 = a.toNat ∧ Wire.read msg (i+12) 8 = b.toNat ∧
  Wire.read msg (i+20) 8 = c.toNat ∧ Wire.read msg (i+28) 8 = d.toNat

def Match (msg : Bytes) (i : Nat) (id : UInt32) (a b c d : Ptr)
    (menu : Bool) (lots : Ptr) (live : Bool) :=
  Wire.read msg i 4 = id.toNat ∧ (lots = 0 ∨ live = true) ∧
    ((menu = false ∧ lots = 0) ∨ Epochs msg i a b c d)

variable (im : BytesAt s p msg) (wide : i+44 ≤ msg.length)
include im wide

theorem admitted :
    agrees (atOffset p i) id a b c d menu lots live s = .ok true t ↔
      Match msg i id a b c d menu lots live ∧ t = s := by
  have who : (s.readU32 (atOffset p i+0)).toNat = Wire.read msg i 4 := by
    rw [UInt64.add_zero]
    exact read32 im i (by omega)
  rw [agrees,bind (RouteRule.intLoad ..),bind (RouteRule.wordLoad ..),
    bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..)]
  rw [pure_ok_iff,eq_comm (a:=true)]
  simp only [Match,Epochs,Bool.and_eq_true,Bool.or_eq_true,Bool.not_eq_true',
    beq_iff_eq,← UInt32.toNat_inj,who,and_assoc]
  have field (off : Ptr) (fit : off.toNat ≤ 28) (v : Ptr) :
      s.readU64 (atOffset p i+off) = v ↔ Wire.read msg (i+off.toNat) 8 = v.toNat := by
    rw [← UInt64.toNat_inj,RestingFields.word im _ _ (by omega)]
  rw [field 4 (by decide),field 12 (by decide),field 20 (by decide),field 28 (by decide)]
  rfl

theorem bound :
    signed (atOffset p i) exact lots s = .ok true t ↔
      RestingRows.lots msg i = (if exact then lots.toNat else 0) ∧ t = s := by
  have amount : (s.readU64 (atOffset p i+36)).toNat = RestingRows.lots msg i :=
    RestingFields.word im i 36 (by change i+36+8 ≤ _;omega)
  rw [signed,bind (RouteRule.wordLoad ..)]
  cases exact <;> simp [pure_ok_iff,← UInt64.toNat_inj,amount]

end Program.FillCandidateRead
