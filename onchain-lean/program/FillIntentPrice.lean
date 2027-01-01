import FillIntentRows
import FillLimit
import FillCandidateRead

namespace Program.FillIntentPrice
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FillIntent (priced)
open PlaceShape (bit)
open CollectSequence (bind)
variable {s t : SvmState} {p len a b c x y z : Ptr} {msg : Bytes}

open FillIntentRows (Shape count)
open FillLimit (Allowed)

/-- The side and both limits come from the signed bytes. Quote
availability and maker eligibility are separate checks. -/
def AllowedAt (msg : Bytes) (a b c x y z : Ptr) :=
  Allowed (bit msg 39 == 1) (Wire.read msg 40 8) (Wire.read msg 48 8) (Wire.read msg 56 8)
    a.toNat b.toNat c.toNat x.toNat y.toNat z.toNat

theorem pricedIff (im : BytesAt s p msg) (fmt : Shape msg) :
    priced p a b c x y z s = .ok true t ↔ AllowedAt msg a b c x y z ∧ t = s := by
  have len := fmt.1
  have side : s.readU8 (p+39) = bit msg 39 := PlaceShape.byteAt im 39 (by omega)
  have q : (s.readU64 (p+40)).toNat = Wire.read msg 40 8 := read64 im 40 (by omega)
  have limit : (s.readU64 (p+48)).toNat = Wire.read msg 48 8 := read64 im 48 (by omega)
  have budget : (s.readU64 (p+56)).toNat = Wire.read msg 56 8 := read64 im 56 (by omega)
  rw [priced,bind (RouteRule.byteLoad ..),bind (RouteRule.wordLoad ..),
    bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),pure_ok_iff,
    eq_comm (a:=true),FillLimit.checked,side,q,limit,budget]
  rfl

theorem noPrice (im : BytesAt s p msg) (fmt : Shape msg) :
    priced p a b c x y z s = .ok false t ↔ ¬ AllowedAt msg a b c x y z ∧ t = s := by
  have base := pricedIff (t:=s) (a:=a) (b:=b) (c:=c) (x:=x) (y:=y) (z:=z) im fmt
  rw [priced,bind (RouteRule.byteLoad ..),bind (RouteRule.wordLoad ..),
    bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..)] at base ⊢
  simp only [pure_ok_iff,and_true,eq_comm (a:=true)] at base
  rw [pure_ok_iff,eq_comm (a:=false),← base]
  simp

end Program.FillIntentPrice
