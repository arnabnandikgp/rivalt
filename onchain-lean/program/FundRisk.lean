import FundRiskWrite

namespace Program.FundRisk
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk

def seq (a : Raw) := CashWire.word a 230 + 1
def CanBump (a : Raw) := Transfer.next (CashWire.word a 230) = some (seq a)

def update (p old endWord e : Ptr) : SolanaM Unit := do
  FundRiskWrite.save p old endWord e
  Owner.bump p 230
  storeU64 e 232 (← loadU64 p 230)

def Effect (s t : SvmState) (p e : Ptr) (a f : Raw) (y : Int × Nat) :=
  ∃ v, ObserveWrite.Block 243 s v p (FundFinalPlan.risk a f y (seq a)).data ∧
    Chunk v t (e+232) 8 (encode 8 (seq a).toNat)

variable {s : SvmState} {p e old endWord : Ptr} {a f : Raw} {y : Int × Nat}

theorem unique {v : Ptr} (h : Transfer.next (CashWire.word a 230) = some v) : seq a = v := by
  unfold Transfer.next at h
  split at h
  · exact Option.some.inj h
  · contradiction

theorem run (im : BytesAt s p a.data) (sz : a.data.length = 243)
    (src : BytesAt s (e+208) (enc 16 (index a f y))) (room : e.toNat+240 ≤ p.toNat)
    (eq : old.toNat = epoch a) (inc : epoch a+1 < 2^64)
    (stamp : endWord.toBitVec.toInt = FundFinalPlan.next a f) :
    Spec s (update p old endWord e) (CanBump a) (fun t => Effect s t p e a f y) := by
  obtain ⟨u,op,out,seen,_⟩ := FundRiskWrite.run im sz src eq inc stamp
  have top := p.toNat_lt
  have pos : (e+232).toNat = e.toNat+232 := u64_add_ofNat_toNat_noWrap (k := 232) (by omega)
  have step := OwnerProof.bumpStep u p 230
  rw [seen] at step
  unfold update CanBump
  apply skip op
  cases h : Transfer.next (CashWire.word a 230) with
  | none =>
    rw [h] at step
    refine ⟨by simp,?_⟩
    intro t done
    rw [bind_ok_iff,OwnerContext.one] at done
    obtain ⟨_,bad,_⟩ := done
    rw [step] at bad
    contradiction
  | some v =>
    obtain rfl := unique h
    rw [h] at step
    apply skip step
    let w := u.writeU64 (p+230) (seq a)
    have load : loadU64 p 230 w = .ok (seq a) w := by
      change SvmStep.ok (w.readU64 (p+230)) w = _
      rw [show w.readU64 (p+230) = seq a from SvmState.readU64_writeU64_same ..]
    apply loadThen load
    have b := FundWrite.next out 230 (seq a) (by decide)
    have chunk := FundChunk.word w (e+232) (seq a) (by omega)
    have saved : storeU64 e 232 (seq a) w = .ok () (w.writeU64 (e+232) (seq a)) := rfl
    exact (build saved (F := fun t => Effect s t p e a f y) ⟨_,b,chunk⟩).map
      (by simp) (fun _ _ ok => ok)

end Program.FundRisk
