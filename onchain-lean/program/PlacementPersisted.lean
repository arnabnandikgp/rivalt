import PlacementDestination

namespace Program.PlacementPersisted
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceWritten (Sources)
open PlacementDestination (row start old index select bounded rowNat previous)
open FundChunk (Chunk)
open PlaceSaved (stored)
open PlaceLayout (placed)
open CollectSequence (bind)
variable {s t u : SvmState} {p m r x ix id : Ptr} {msg data image : Bytes}
    {margin financial signer : Key}

structure Result (s t : SvmState) (p id : Ptr) (data image : Bytes) (j : Nat) (total : Ptr) : Prop where
  mask : ∃ n : UInt16, BytesAt t (p+107) (encode 2 n.toNat) ∧
    ∀ k, k < 16 → n.toNat.testBit k =
      if id.toNat % 16 = k then true else (Wire.read data 107 2).testBit k
  bytes : BytesAt t (row p id) image
  kept : ∀ z : Ptr, s.stackSp.toNat ≤ z.toNat → ¬inSpanNat (p+107) 2 z →
    ¬inSpanNat (row p id) 390 z → t.mem z = s.mem z
  trace : traceOf t = traceOf (OwnerTriple.logged s [RestingPayload.payload image j total])

theorem finish {n : UInt16} {j : Nat} {total : Ptr}
    (fit : p.toNat+6349 ≤ 2^64) (above : s.stackSp.toNat ≤ p.toNat)
    (change : Chunk s u (p+107) 2 (encode 2 n.toNat))
    (bits : ∀ k, k < 16 → n.toNat.testBit k =
      if (id &&& 15).toNat = k then true else (Wire.read data 107 2).testBit k)
    (receipt : PlaceReceipt.Result u t (row p id) image j total) :
    Result s t p id data image j total := by
  have bound := bounded id
  have dest := rowNat fit id
  have addr : (p+107).toNat = p.toNat+107 := u64_add_ofNat_toNat_noWrap (k := 107) (by omega)
  have level := change.level
  simp only [index] at bits
  refine ⟨⟨n,⟨change.write.data.fits,?_⟩,bits⟩,receipt.bytes,?_,
    receipt.trace.trans (OwnerEmit.loggedTrace _ change.write.quiet)⟩
  · intro i hi
    have lt : i < 2 := by simpa only [width] using hi
    have atByte : (p+107+UInt64.ofNat i).toNat = (p+107).toNat+i :=
      u64_add_ofNat_toNat_noWrap (by omega)
    rw [receipt.kept _ (by rw [level];omega) (by unfold inSpanNat;omega),change.write.data.data]
  · intro z hi head tail
    exact (receipt.kept _ (by rw [level];exact hi) tail).trans (change.frame z head)

theorem packed (src : Sources s p m (r+10) x ix margin financial signer msg)
    (page : FundBuffer.Source s p data) (size : data.length = 6349)
    (afterPage : p.toNat+6349 ≤ ix.toNat)
    (fmt : PlaceShape.Format msg true) (ok : PlaceTerms.Policy msg)
    (room : 232 ≤ s.stackSp.toNat) (id gen rev risk total : Ptr) (bump : UInt8) :
    ∃ t, PlacementPosting.write p ix m r x id gen rev risk total bump true s = .ok () t ∧
      Result s t p id data (stored true (old data id)
        (placed msg margin financial signer id gen rev risk bump)) (201+PlaceShape.rows msg*44) total := by
  obtain ⟨u,n,op,change,bits⟩ := PlaceMask.mark page.image (by omega)
    (i := id &&& 15) (by rw [index];omega) true
  obtain ⟨sources,before,above⟩ := select src page size afterPage id change
  obtain ⟨t,write,result⟩ := PlaceReceipt.complete sources fmt ok before (previous size id)
    above (by rw [change.level];exact room) id gen rev risk total bump
  refine ⟨t,?_,finish (by have := page.image.fits;omega) page.above change bits result⟩
  simp only [PlacementPosting.write,ite_true,bind op]
  exact write

theorem individual (src : Sources s p m (r+10) x ix margin financial signer msg)
    (order : FundBuffer.Source s p data) (size : data.length = 390)
    (fmt : PlaceShape.Format msg false) (ok : PlaceTerms.Policy msg)
    (room : 232 ≤ s.stackSp.toNat) (id gen rev risk total : Ptr) (bump : UInt8) :
    ∃ t, PlacementPosting.write p ix m r x id gen rev risk total bump false s = .ok () t ∧
      PlaceReceipt.Result s t p (stored false data
        (placed msg margin financial signer id gen rev risk bump)) (201+PlaceShape.rows msg*44) total :=
  PlaceReceipt.complete src fmt ok order.image size order.above room id gen rev risk total bump

end Program.PlacementPersisted
