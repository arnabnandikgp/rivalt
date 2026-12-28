import CashLedger
import OwnerEmit

namespace Program.CashEmit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashEntry OwnerEvents EventBuffer OwnerEmit

/-! In an external movement the second account is a classic token
account. Its amount is eight bytes at 64 in either direction. -/
def cashAt (ma x : Ptr) := AccountView.dataPtr x + (if ma == x then 83 else 64)

structure Inputs (s : SvmState) (ma src dst kind : Ptr) (e : Movement) : Prop where
  header : OwnerEmit.Header s ma src dst kind e
  left : Field s (cashAt ma src) e.sourceAfter
  right : Field s (cashAt ma dst) e.destinationAfter

def amounts (buf ma src dst n : Ptr) : SolanaM Unit := do
  let e := buf+16
  storeU64 e 154 n
  let a := if ma == src then 83 else 64
  let b := if ma == dst then 83 else 64
  storeU64 e 162 (← loadU64 (AccountView.dataPtr src) a)
  storeU64 e 170 (← loadU64 (AccountView.dataPtr dst) b)
  sysLogData buf 1

theorem parts (ma src dst n kind : Ptr) :
    Cash.movement ma src dst n kind = (do
      let buf ← stackAlloc 200
      beginEvent ma buf
      identities buf ma src dst kind
      amounts buf ma src dst n : SolanaM Unit) := by
  simp only [beginEvent,identities,GovernRole.assoc]
  rfl

theorem amountStep {s t : SvmState} {p ma src dst kind : Ptr} {e : Movement}
    (input : Inputs s ma src dst kind e) (b : Built s t p (parties p e)) :
    ∃ post, amounts p ma src dst e.amount t = .ok () post ∧ Emits s post e := by
  let q := p+16
  have b1 := wide b (q+154) e.amount (by simp [partiesSize,q,UInt64.add_assoc])
    (by simp [partiesSize])
  have b2 := wide b1 (q+162) e.sourceAfter (by simp [partiesSize,width,q,UInt64.add_assoc])
    (by simp [partiesSize,width])
  have b3 := wide b2 (q+170) e.destinationAfter (by simp [partiesSize,width,q,UInt64.add_assoc])
    (by simp [partiesSize,width])
  let u := ((t.writeU64 (q+154) e.amount).writeU64 (q+162) e.sourceAfter).writeU64
    (q+170) e.destinationAfter
  have built : Built s u p (description p ++ movement e) := by
    simp only [parties,prefixBytes,movement,List.append_assoc] at b3 ⊢
    exact b3
  have done := finish built (by simp [movement,width])
  have debit := fromField b1 input.left
  have dest := fromField b2 input.right
  unfold cashAt at debit dest
  unfold q at debit dest
  refine ⟨OwnerTriple.logged u [movement e],?_,⟨loggedTrace _ built.trace,built.keeps⟩⟩
  simp only [amounts,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,storeU64,rawStoreU64,debit,dest]
  exact done

theorem emitted {s : SvmState} {ma src dst kind : Ptr} {e : Movement}
    (input : Inputs s ma src dst kind e) :
    ∃ post, Cash.movement ma src dst e.amount kind s = .ok () post ∧ Emits s post e := by
  obtain ⟨p,t,alloc,beg,b⟩ := beginStep input.header
  obtain ⟨u,keys,k⟩ := identityStep input.header b
  obtain ⟨v,done,h⟩ := amountStep input k
  refine ⟨v,?_,h⟩
  simp only [parts,Bind.bind,SolanaM.bind,alloc,beg,keys,done]

end Program.CashEmit
