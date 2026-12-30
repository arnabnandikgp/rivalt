import FundCarry

namespace Program.FundReset
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk

/-! A closed epoch clears the accumulated rate, time and sequence but
retains the last 48 bytes (observation coordinates and digest). -/
def save (x epoch : Ptr) : SolanaM Unit := do
  storeU64 x 42 (epoch+1)
  Wide.set (x+50) 0 0
  Wide.set (x+66) 0 0
  Wide.set (x+82) 0 0
  storeU32 x 98 0

theorem zeros :
    encode 16 0 ++ encode 16 0 ++ encode 16 0 ++ encode 4 0 = Creation.zeros 52 := by decide

theorem next (old : Ptr) (n : Nat) (eq : old.toNat = n) (bound : n+1 < 2^64) :
    (old+1).toNat = n+1 := by
  rw [UInt64.toNat_add,eq,show (1:Ptr).toNat = 1 by rfl,Nat.mod_eq_of_lt bound]

theorem run {s : SvmState} {p old : Ptr} {x a : Raw}
    (im : BytesAt s p x.data) (sz : x.data.length = 150) (eq : old.toNat = epoch a)
    (bound : epoch a+1 < 2^64) :
    ∃ t, save p old s = .ok () t ∧ ObserveWrite.Block 150 s t p (reset a x).data ∧
      t.stackSp = s.stackSp := by
  have fit := im.fits
  have pos (i : Nat) (ok : i ≤ 98) : (p+UInt64.ofNat i).toNat = p.toNat+i :=
    u64_add_ofNat_toNat_noWrap (by omega)
  have p42 : (p+42).toNat = p.toNat+42 := pos 42 (by decide)
  have p50 : (p+50).toNat = p.toNat+50 := pos 50 (by decide)
  have p66 : (p+66).toNat = p.toNat+66 := pos 66 (by decide)
  have p82 : (p+82).toNat = p.toNat+82 := pos 82 (by decide)
  have p98 : (p+98).toNat = p.toNat+98 := pos 98 (by decide)
  have f (q : Ptr) (h : q.toNat+16 ≤ 2^64) (t : SvmState) :
      ∃ u, Wide.set q 0 0 t = .ok () u ∧ Chunk t u q 16 (encode 16 0) := by
    obtain ⟨u,op,w⟩ := WideOperation.set t (p := q) h 0 0
    exact ⟨u,op,wide w h⟩
  let t := s.writeU64 (p+42) (old+1)
  have one := FundChunk.word s (p+42) (old+1) (by omega)
  obtain ⟨u,op1,b⟩ := f (p+50) (by omega) t
  obtain ⟨v,op2,c⟩ := f (p+66) (by omega) u
  obtain ⟨w,op3,d⟩ := f (p+82) (by omega) v
  have two := one.join b (FundObservation.add p 42 8) (by omega)
  have three := two.join c (FundObservation.add p 42 24) (by omega)
  have four := three.join d (FundObservation.add p 42 40) (by omega)
  have out := four.join (FundChunk.small w (p+98) 0 (by omega)) (FundObservation.add p 42 56) (by omega)
  have post : save p old s = .ok () (w.writeU32 (p+98) 0) :=
    (bind_ok_iff ..).mpr ⟨(),t,rfl,(bind_ok_iff ..).mpr ⟨(),_,op1,
      (bind_ok_iff ..).mpr ⟨(),_,op2,(bind_ok_iff ..).mpr ⟨(),_,op3,rfl⟩⟩⟩⟩
  have bytes := out.write
  rw [next old _ eq bound,show (0:UInt32).toNat = 0 by rfl] at bytes
  refine ⟨_,post,?_,out.level⟩
  have rewrite : encode 8 (epoch a+1) ++ Creation.zeros 52 =
      encode 8 (epoch a+1) ++ encode 16 0 ++ encode 16 0 ++ encode 16 0 ++ encode 4 0 := by
    rw [← zeros];simp only [List.append_assoc]
  simp only [reset,rewrite]
  apply (FundWrite.initial im sz).step _ (by simp [width])
  exact StoreImage.put im 42 _ (by simp [width,sz]) (by simp [width])
    bytes.data.data bytes.frame bytes.quiet

end Program.FundReset
