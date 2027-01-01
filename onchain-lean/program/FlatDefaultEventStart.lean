import FlatDefaultEventInput

namespace Program.FlatDefaultEventStart
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FundBuffer (Prefix Source headerBytes)
open EventBuffer (descriptor)
open Governance (field asBytes)
open AdlPermitRule (address)
open CollectSequence (bind)
open SweepFeesBuffer (constant octet)

open FlatDefaultData (Data Width)
open FlatDefaultRows (Rows changed)
open FlatDefaultSpace (Space)
open FlatDefaultRead (Journal)
open FlatDefaultFunds (Balances)

open FlatDefaultEventInput (Sources)
open FlatDefaultDebt (low high)
open FlatDefaultReserve (atom returned)
open FlatDefaultBudget (nfit rfit)

def initial (p : Ptr) (b : Bundle) :=
  headerBytes p 277 0xc3ec148f4c42569a ++ address b.d ++ mid b ++ field b.risk.raw 222 8 ++
    field b.ip.raw 129 8 ++ address b.ip ++ advance b.r 108 ++ encode 8 (epoch b)

def start (q : Slots) : SolanaM Ptr := do
  let p ← FundBuffer.header 296 277 0xc3ec148f4c42569a
  let e := p+16
  memcpy (e+9) (keyPtr q.d) 32
  memcpy (e+41) (dataPtr q.m+42) 4
  memcpy (e+53) (dataPtr q.ip+129) 8
  memcpy (e+61) (keyPtr q.ip) 32
  memcpy (e+93) (dataPtr q.r+108) 8
  memcpy (e+101) (dataPtr q.j+116) 8
  memcpy (e+45) (dataPtr q.risk+222) 8
  return p

theorem written (src : Sources s q b) (w : Width b) (room : 296 ≤ s.stackSp.toNat) :
    let p := s.stackSp-296
    ∃ t, start q s = .ok p t ∧ Prefix 296 s t p (initial p b) 109 := by
  obtain ⟨_,op,h⟩ := FundBuffer.startHeader s 296 277 0xc3ec148f4c42569a
    (by decide) (by decide) room
  obtain ⟨_,o1,a⟩ := h.copy src.domain 32 (width ..)
  have midSize : (mid b).length = 4 := by
    simp only [mid,field,List.length_take,List.length_drop];have := w.m;omega
  obtain ⟨_,o2,c⟩ := a.copy src.market 4 midSize
  obtain ⟨hole,len,pre⟩ := FlatDefaultGap.skip c
  have genSize : (field b.ip.raw 129 8).length = 8 := by
    simp only [field,List.length_take,List.length_drop];have := w.ip;omega
  obtain ⟨_,o3,d⟩ := pre.copy src.generation 8 genSize
  obtain ⟨_,o4,e⟩ := d.copy src.position 32 (width ..)
  obtain ⟨_,o5,f⟩ := e.copy src.sequence 8 (width ..)
  obtain ⟨_,o6,g⟩ := f.copy src.period 8 (width ..)
  rw [List.append_assoc _ (field b.ip.raw 129 8),List.append_assoc _ (_ ++ address b.ip),
    List.append_assoc _ (_ ++ advance b.r 108)] at g
  obtain ⟨u,o7,done⟩ := FlatDefaultGap.fill g c.length len src.epoch w.risk
  refine ⟨u,?_,?_⟩
  · rw [start,bind op]
    refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o6,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o7,?_⟩
    rfl
  · simp only [initial,List.append_assoc] at done ⊢
    exact done

end Program.FlatDefaultEventStart
