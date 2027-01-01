import PlacementMemberDecision
import LaneCashProbe
import BankReleasePageSlot
import LaneCashPageSize

namespace Program.PlacementTickFind
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open TickAddress (buffer args search)
open TickSelect (derivePage findPage header)
open CollectSequence (bind refused)
open CollectView (View Effect)
open CollectTable (input)
open AccountImage (KeyAt)
variable {s t u v w : SvmState} {ctx r dst buf pid acc p a q : Ptr}
    {k : Key} {raw : Raw} {extra : List Raw} {prior : List Key}

theorem found (room : 128 ≤ s.stackSp.toNat) (lo : s.stackSp.toNat ≤ ctx.toNat)
    (hi : ctx.toNat+8 ≤ 2^64) (ok : derivePage ctx r dst s = .ok (buf,pid) t) :
    buf = buffer s ∧ pid = s.readU64 ctx ∧ Frame s t 128 ∧
      ∃ k, KeyAt t (buf+88) k ∧ Address.result (search s ctx r dst) (buf+88) = some k := by
  have saved : (args s r dst).readU64 ctx = s.readU64 ctx :=
    MemBytes.readU64_of_mem_eq hi (fun j ge _ => (TickAddress.stores r dst room).keep j (by omega))
  have get : loadU64 ctx 0 (args s r dst) = .ok (s.readU64 ctx) (args s r dst) := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,saved]
  let b := buffer s
  change (do
    let id ← loadU64 ctx 0
    Owner.check ((← tryFindProgramAddress b 5 id (b+88) (b+120)) == 0)
    return (b,id) : SolanaM (Ptr × Ptr)) (args s r dst) = _ at ok
  rw [bind get,bind_ok_iff] at ok
  obtain ⟨code,z,op,done⟩ := ok
  simp only [Owner.check,bind_ok_iff,OwnerContext.one,require_ok_iff,beq_iff_eq,
    pure_ok_iff,Prod.mk.injEq] at done
  obtain ⟨y,⟨eq,sy⟩,⟨eb,ep⟩,st⟩ := done
  subst code y buf pid t
  have res : search s ctx r dst = .ok 0 z := op
  let k := BankWire.identity (readPubkey z (b+88))
  have ans : Address.result (search s ctx r dst) (b+88) = some k := by
    rw [res];rfl
  obtain ⟨v,_,fr,key,run⟩ := TickAddress.returned room lo hi ans
  rw [res] at run
  cases run
  exact ⟨rfl,rfl,fr,k,key,ans⟩

theorem readonly (r dst buf pid acc : Ptr) : BankActiveProbe.ReadOnly (header r dst buf pid acc) := by
  unfold TickSelect.header
  apply BankActiveProbe.bind (LaneEndReads.writable _ _)
  intro
  apply BankActiveProbe.bind (LaneCashProbe.header _ _ _ _ _)
  intro
  iterate 11
    apply BankActiveProbe.bind (fun _ => rfl)
    intro
  apply BankActiveProbe.bind (BankActiveProbe.check _ _)
  intro
  exact fun _ => rfl

theorem result (im : Image (input s) acc raw) (lo : s.stackSp.toNat ≤ 0x400000000)
    (op : header r dst buf pid acc s = .ok p t) :
    p = AccountView.dataPtr acc ∧ t = s ∧ raw.data.length = 4393 := by
  have same := readonly r dst buf pid acc s
  rw [op] at same
  exact ⟨BankReleasePageSlot.header op,same,LaneCashPageSize.size im lo op⟩

end Program.PlacementTickFind
