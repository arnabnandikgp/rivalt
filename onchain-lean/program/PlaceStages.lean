import PlaceAdvance

namespace Program.PlaceStages
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceMovement (event)
open CollectSequence (bind)
variable {s : SvmState} {p r : Ptr} {margin record : Bytes} {packed complete : Bool}

structure Inputs (s : SvmState) (p r : Ptr) (margin record : Bytes) : Prop where
  ma : FundBuffer.Source s p margin
  recBytes : FundBuffer.Source s r record
  maWidth : 109 ≤ margin.length
  recWidth : 124 ≤ record.length
  apart : p.toNat+109 ≤ r.toNat
  room : 112 ≤ s.stackSp.toNat

def seq (record : Bytes) := PlaceTerms.word record 108
def parent (margin : Bytes) := PlaceTerms.word margin 101
def nonce (record : Bytes) := PlaceTerms.word record 116

def logs (packed : Bool) (record : Bytes) : List Bytes :=
  if packed then [event record (Wire.read record 108 8 + 1)] else []

structure Attempt (s t : SvmState) (packed : Bool) (record : Bytes) : Prop where
  trace : traceOf t = traceOf (OwnerTriple.logged s (logs packed record))
  keep : ∀ z : Ptr, s.stackSp.toNat ≤ z.toNat → t.mem z = s.mem z

theorem loads (h : Inputs s p r margin record) :
    PlaceExit.finish p r packed complete s = (do
      if packed then
        SolanaM.require (seq record != 0xffffffffffffffff) 6010
        PlaceExit.movement r (seq record+1)
      PlaceExit.counters p r (seq record) (parent margin) (nonce record) complete) s := by
  have width := h.recWidth
  have a : loadU64 r 108 s = .ok (seq record) s := by
    have eq : s.readU64 (r+108) = seq record := PlaceTerms.atWord h.recBytes.image 108 (by omega)
    rw [← eq];rfl
  have b : loadU64 p 101 s = .ok (parent margin) s := by
    have eq : s.readU64 (p+101) = parent margin := PlaceTerms.atWord h.ma.image 101 h.maWidth
    rw [← eq];rfl
  have c : loadU64 r 116 s = .ok (nonce record) s := by
    have eq : s.readU64 (r+116) = nonce record := PlaceTerms.atWord h.recBytes.image 116 width
    rw [← eq];rfl
  rw [PlaceExit.finish,bind a,bind b,bind c]

theorem seqRead (h : Inputs s p r margin record) :
    (seq record).toNat = Wire.read record 108 8 := by
  have width := h.recWidth
  have eq : s.readU64 (r+108) = seq record := PlaceTerms.atWord h.recBytes.image 108 (by omega)
  rw [← eq]
  exact read64 h.recBytes.image 108 (by omega)

theorem before (h : Inputs s p r margin record) (no : ¬ Wire.read record 108 8 + 1 < 2^64) :
    PlaceExit.finish p r true complete s = .err 6010 s := by
  rw [← seqRead h] at no
  rw [loads h,Bool.eq_false_iff.mpr (mt (PlaceAdvance.can _).mp no)]
  rfl

theorem after (h : Inputs s p r margin record)
    (ready : packed = true → Wire.read record 108 8+1 < 2^64) (complete : Bool) :
    ∃ u, Attempt s u packed record ∧
      PlaceExit.finish p r packed complete s =
        PlaceExit.counters p r (seq record) (parent margin) (nonce record) complete u := by
  rw [loads h]
  cases packed
  · exact ⟨s,⟨by rw [logs,ite_eq_right (by decide),OwnerTriple.noneLogged],fun _ _ => rfl⟩,rfl⟩
  · have next := ready rfl
    rw [← seqRead h] at next
    obtain ⟨u,op,e⟩ := PlaceMovement.emit h.recBytes h.recWidth h.room (seq record+1)
    refine ⟨u,⟨?_,e.keep⟩,?_⟩
    · have eq : (seq record+1).toNat = Wire.read record 108 8+1 := by
        rw [u64_add_toNat_noWrap next,seqRead h];rfl
      rw [eq] at e
      exact e.trace
    · simp only [ite_true,(PlaceAdvance.can _).mpr next,Bind.bind,SolanaM.bind,
        SolanaM.require,SolanaM.pure,op]

end Program.PlaceStages
