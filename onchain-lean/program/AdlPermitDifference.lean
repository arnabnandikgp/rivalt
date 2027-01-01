import AdlPermitSubtract

namespace Program.AdlPermitDifference
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)

open WideMemory TickCell
open WideDivide (pack)
open FundSigned (signed)
open TickMemberActive (Fields)
open Venue.Tick (Cell Member)
open TickDelta (Limits)
open CollectSequence (bind)
open AdlPermitExposure (removable subtract)
variable {s t u v : SvmState} {d p m w : Ptr} {x : Member} {c : Cell}
open AdlPermitSubtract (calculate keptHeader saved Kept)

def allowed (c : Cell) (x : Member) := -(2^127) ≤ c.weight-x.weight ∧ c.weight-x.weight < 2^127

structure Image (s t : SvmState) (d p : Ptr) (c : Cell) (x : Member) : Prop where
  frame : Kept s t d
  count : t.readU32 d = s.readU32 p - 1
  gen : t.readU64 (d+4) = s.readU64 (p+4)
  qty : value t (d+12) = pack (c.q - x.q)
  wt : value t (d+28) = pack (c.weight - x.weight)
  cash : value t (d+44) = pack (c.cash - x.cash)

theorem calculateImage (z : AdlPermitSubtract.Room d p m) (h : Fields s m x)
    (limits : Limits x) (before : cell s p w = c) :
    ∃ t, Image s t d p c x ∧ ∀ u, calculate d p m (s.readU32 p-1) s = .ok () u ↔
      allowed c x ∧ u = t := by
  have src := TickAdjust.read s p w
  rw [before] at src
  have wt : -(2^127) ≤ c.weight ∧ c.weight < 2^127 := by
    have := size s (p+28)
    rw [← before]
    simp only [cell,signed]
    split <;> omega
  obtain ⟨a,write,fr,count,gen⟩ := AdlPermitSubtract.head s z (s.readU32 p-1)
  obtain ⟨ap,hp,am,hm⟩ := z
  have p12 : (p+12).toNat = p.toNat+12 := u64_add_ofNat_toNat_noWrap (k:=12) (by omega)
  have p28 : (p+28).toNat = p.toNat+28 := u64_add_ofNat_toNat_noWrap (k:=28) (by omega)
  have p44 : (p+44).toNat = p.toNat+44 := u64_add_ofNat_toNat_noWrap (k:=44) (by omega)
  have m27 : (m+27).toNat = m.toNat+27 := u64_add_ofNat_toNat_noWrap (k:=27) (by omega)
  have m43 : (m+43).toNat = m.toNat+43 := u64_add_ofNat_toNat_noWrap (k:=43) (by omega)
  have m59 : (m+59).toNat = m.toNat+59 := u64_add_ofNat_toNat_noWrap (k:=59) (by omega)
  have d12 : (d+12).toNat = d.toNat+12 := u64_add_ofNat_toNat_noWrap (k:=12) (by omega)
  have d28 : (d+28).toNat = d.toNat+28 := u64_add_ofNat_toNat_noWrap (k:=28) (by omega)
  have d44 : (d+44).toNat = d.toNat+44 := u64_add_ofNat_toNat_noWrap (k:=44) (by omega)
  have fq : Fits (d+12) := by unfold Fits;omega
  have fw : Fits (d+28) := by unfold Fits;omega
  have fc : Fits (d+44) := by unfold Fits;omega
  obtain ⟨b,qty,one⟩ := WideOperation.sub a fq (p+12) (m+27)
  rw [fr.read _ (by omega) (by omega),fr.read _ (by omega) (by omega),src.qty,h.qty,
    CollectAmounts.difference] at one
  have f1 := fr.thenDo (saved one (by omega) (by omega))
  obtain ⟨u,weight,two⟩ := WideOperation.sub b fw (p+28) (m+43)
  rw [f1.read _ (by omega) (by omega),f1.read _ (by omega) (by omega),src.wt,h.weight,
    CollectAmounts.difference] at two
  have f2 := f1.thenDo (saved two (by omega) (by omega))
  obtain ⟨t,funds,three⟩ := WideOperation.sub u fc (p+44) (m+59)
  rw [f2.read _ (by omega) (by omega),f2.read _ (by omega) (by omega),src.funds,h.cash,
    CollectAmounts.difference] at three
  have f3 := f2.thenDo (saved three (by omega) (by omega))
  have c1 := keptHeader (d:=d) one (by omega)
  have c2 := keptHeader (d:=d) two (by omega)
  have c3 := keptHeader (d:=d) three (by omega)
  refine ⟨t,⟨f3,c3.1.trans (c2.1.trans (c1.1.trans count)),c3.2.trans (c2.2.trans (c1.2.trans gen)),
    ?_,?_,three.eq⟩,?_⟩
  · rw [three.other fq (by unfold Apart;omega),two.other fq (by unfold Apart;omega),one.eq]
  · rw [three.other fw (by unfold Apart;omega),two.eq]
  intro v
  rw [calculate,bind write,bind qty,bind weight,bind (WideOperation.sign ..),
    bind (WideOperation.sign ..),bind (WideOperation.sign ..),
    f2.read (p+28) (by omega) (by omega),f2.read (m+43) (by omega) (by omega),two.eq,
    src.wt,h.weight,bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,AdlPermitSubtract.fitsWeight c.weight x.weight wt limits.weight]
  constructor
  · rintro ⟨_,⟨ok,rfl⟩,op⟩
    rw [funds] at op
    exact ⟨ok,(SvmStep.ok.inj op).2.symm⟩
  · rintro ⟨ok,rfl⟩
    exact ⟨_,⟨ok,rfl⟩,funds⟩

end Program.AdlPermitDifference
