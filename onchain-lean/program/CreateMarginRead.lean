import CreateMargin
import CreateSettle

namespace Program.CreateMarginRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateBank CreateMargin CreateMarginStore OwnerImage

/-! Read the post-allocation domain and mode. A mode refusal must occur
after the domain check and before writing any margin bytes. -/

structure Readback (w : SvmState) (g dom d pid msg : Ptr) (e : Env) (a r : Raw)
    (id : UInt32) (mode : UInt8) : Prop where
  domain : View w dom pid e r
  input : BytesAt w (msg+8) (fields id mode)
  source : w.stackSp.toNat ≤ (msg+8).toNat
  target : w.stackSp.toNat ≤ (AccountView.dataPtr d).toNat
  parent : Apart (AccountView.dataPtr d) (AccountView.keyPtr dom) 1698 32
  signer : Apart (AccountView.dataPtr d) (AccountView.keyPtr g) 1698 32
  params : Apart (AccountView.dataPtr d) (msg+8) 1698 5
  payer : w.stackSp.toNat ≤ (g+ABI.accLamportsOffset).toNat
  balance : w.stackSp.toNat ≤ (d+ABI.accLamportsOffset).toNat
  debit : (g+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr d).toNat
  credit : (d+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr d).toNat

theorem modeRead {s : SvmState} {msg : Ptr} {id : UInt32} {mode : UInt8}
    (data : BytesAt s (msg+8) (fields id mode)) :
    loadU8 msg 12 s = .ok mode s := by
  have h := data.data 4 (by simp [fields,width])
  rw [UInt64.add_assoc,show (8:Ptr)+UInt64.ofNat 4 = 12 by rfl] at h
  change s.mem (msg+12) = mode at h
  change SvmStep.ok (s.mem (msg+12)) s = SvmStep.ok mode s
  rw [h]

theorem kept {w t : SvmState} {q p : Ptr}
    (frame : GovernInput.Frame w t 88) (above : w.stackSp.toNat ≤ (q+ABI.accLamportsOffset).toNat)
    (room : (q+ABI.accLamportsOffset).toNat+8 ≤ p.toNat) :
    funds t q = funds w q := by
  let ptr := q+ABI.accLamportsOffset
  have bound := p.toNat_lt
  have im : BytesAt w ptr (encode 8 (w.readU64 ptr).toNat) := by
    refine ⟨?_,Output.word64 rfl⟩
    rw [width];unfold ptr;omega
  have b := OwnerScratch.keepInput im above (GovernInput.below frame)
  have eq := (AccountImage.tagEq b (by simp [width]) (w.readU64 ptr)).mpr
    (List.take_of_length_le (by simp [width]))
  exact congrArg UInt64.toNat eq

def Saved (w post : SvmState) (g d : Ptr) (data : Bytes) :=
  funds post g = funds w g ∧ funds post d = funds w d ∧
    ∃ t, GovernInput.Frame w t 88 ∧ StoreImage.Updated t post (AccountView.dataPtr d) data

variable {w : SvmState} {g dom d pid msg : Ptr} {e : Env} {a r : Raw}
    {id : UInt32} {mode : UInt8} {cash fee : Nat}

theorem finish (h : Readback w g dom d pid msg e a r id mode)
    (alloc : Allocated w g d pid 1698 a.account.key e.runtime.clearing cash fee) (b : UInt8) :
    (domain e r = true ∧ mode ≤ 1 → ∃ post, complete g dom d pid msg b w = .ok () post ∧
      Saved w post g d (CreateMarginStore.bytes r.account.key a.account.key id mode b)) ∧
    (∀ post, complete g dom d pid msg b w = .ok () post → domain e r = true ∧ mode ≤ 1) := by
  have guard := checked h.domain
  have load (t : SvmState) (step : Create.domainRecord dom pid w = .ok () t) :=
    modeRead (OwnerScratch.keepInput h.input h.source (GovernInput.below (guard.frame t step)))
  constructor
  · rintro ⟨valid,small⟩
    obtain ⟨t,step⟩ := guard.iff.mpr valid
    have f := guard.frame t step
    have empty := OwnerScratch.keepInput alloc.zero h.target (GovernInput.below f)
    have data := OwnerScratch.keepInput h.input h.source (GovernInput.below f)
    have first := (GovernInput.keyAfter h.domain.domain.info.address f).bytes
    have second := (GovernInput.keyAfter alloc.signer f).bytes
    obtain ⟨post,save,updates⟩ := written empty first second data h.parent h.signer h.params b
    refine ⟨post,?_,?_,?_,t,f,updates⟩
    · have ok : SolanaM.require (decide (mode ≤ 1)) 6006 t = .ok () t := by
        rw [decide_eq_true small];rfl
      simp only [complete,Bind.bind,SolanaM.bind,step,load t step,ok,save]
    · exact (CreateSettle.unchanged updates _ h.debit).trans (kept f h.payer h.debit)
    · exact (CreateSettle.unchanged updates _ h.credit).trans (kept f h.balance h.credit)
  · intro post ok
    rw [complete,bind_ok_iff,OwnerContext.one] at ok
    obtain ⟨t,step,last⟩ := ok
    refine ⟨guard.iff.mp ⟨t,step⟩,?_⟩
    rw [bind_ok_iff] at last
    obtain ⟨v,u,got,rest⟩ := last
    rw [load t step] at got
    cases got
    rw [bind_ok_iff,OwnerContext.one] at rest
    obtain ⟨_,h,_⟩ := rest
    exact of_decide_eq_true ((require_ok_iff ..).mp h).1

end Program.CreateMarginRead
