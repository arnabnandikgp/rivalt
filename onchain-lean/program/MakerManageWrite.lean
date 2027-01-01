import MakerManageEmit

namespace Program.MakerManageWrite
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}
open MakerManageRule

open MakerManageStore (save written)
open MakerClock (bind)

structure Input (s : SvmState) (a ix : Ptr) (book : Raw) (msg : Bytes) : Prop where
  bookKey : BytesAt s (name a) (asBytes book.account.key)
  image : BytesAt s (data a) book.data
  signed : BytesAt s ix msg
  width : 485 ≤ msg.length
  size : 619 ≤ book.data.length
  room : 664 ≤ s.stackSp.toNat
  above : s.stackSp.toNat ≤ (name a).toNat
  before : (name a).toNat+32 ≤ (data a).toNat
  after : (data a).toNat+619 ≤ ix.toNat

structure Result (s t : SvmState) (a : Ptr) (book : Raw) (msg : Bytes) : Prop where
  image : BytesAt t (data a) (changed book msg).data
  eventLog : traceOf t = traceOf (OwnerTriple.logged s [configured book msg])
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → ¬ inSpanNat (data a) book.data.length j →
    t.mem j = s.mem j

theorem committed (h : Input s a ix book msg) (ok : valid e book msg) :
    ∃ t, MakerManage.write a ix (word book 182) s = .ok () t ∧ Result s t a book msg := by
  obtain ⟨u,wr,level,post⟩ := written h.signed h.width h.image h.size h.after ok
  have fields := MakerManageFields.fields h.size h.width
  have above := h.above
  have before := h.before
  have chunk : FundChunk.Chunk s u (data a) book.data.length (changed book msg).data :=
    ⟨fields.size,post,level⟩
  have key := chunk.keep h.bookKey (.inr (by rw [asBytes,width];exact before))
  obtain ⟨t,emit,log,keep⟩ := MakerManageEmit.run (a := a) (by rw [fields.size];exact h.size)
    fields (by rw [level];exact h.room) ⟨key,by rw [level];exact above⟩
    ⟨post.data,by rw [level];change _ ≤ (data a).toNat;omega⟩
  have stable : OwnerScratch.Below u t t.stackSp := ⟨rfl,keep⟩
  refine ⟨t,?_,OwnerScratch.keepInput post.data (by rw [level];omega) stable,
    log.trans (OwnerEmit.loggedTrace _ post.quiet),?_⟩
  · have split : MakerManage.write a ix (word book 182) = (do
        save (data a) ix (word book 182)
        MakerInit.emit a) := by
      simp only [MakerManage.write,save,GovernRole.assoc,data]
    rw [split,bind wr]
    exact emit
  · intro j hi dis
    exact (keep j (by rw [level];exact hi)).trans (chunk.frame j dis)

end Program.MakerManageWrite
