import BankFinalReceipt

namespace Program.BankSampleScratch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
variable {s t u v : SvmState} {p q len pid mp fp xp : Ptr} {xs ys : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {post : Raw} {log : Bytes}

theorem configuration (space : 88 ≤ s.stackSp.toNat)
    (ok : FundLookup.fundKey mp p pid s = .ok () t) : Frame s t 88 := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 48 0x6363615f646e7566 (by change buf.toNat+48+8 ≤ _;omega)
  have f0 := writePair name 0 (buf+48) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr mp+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr p+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (FundLookup.fundArgs s mp p) = traceOf s := by
    simp only [FundLookup.fundArgs,pairTrace,wordTrace]
    rfl
  exact BankScratch.finish (q := p) (pid := pid) (count := 3) (off := 56) f2 top (by decide) quiet ok

theorem keysFrame (space : 88 ≤ s.stackSp.toNat)
    (ok : FundLookup.keys mp fp xp pid s = .ok () u) : Frame s u 88 := by
  rw [FundLookup.splitKeys,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨t,first,second⟩ := ok
  have frame := configuration space first
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have init : Below s t buf := by
    have level := frame.level
    exact ⟨UInt64.toNat_inj.mp (by omega),frame.keep⟩
  have name := writePair init 0 (buf+48) 8 (by change buf.toNat+0+16 ≤ _;omega)
  have last := writePair name 32 (AccountView.dataPtr xp+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (FundLookup.accArgs t buf xp) = traceOf s := by
    simp only [FundLookup.accArgs,pairTrace,frame.trace]
  exact BankScratch.finish (q := xp) (pid := pid) (count := 3) (off := 56) last top (by decide) quiet second

theorem accounts (space : 88 ≤ s.stackSp.toNat)
    (ok : Fund.accounts mp fp xp pid s = .ok () t) : Frame s t 88 := by
  rw [FundAccounts.parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,front,lookup⟩ := ok
  simp only [FundAccounts.inspect,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,requireWritable_ok_iff] at front
  obtain ⟨a,one,b,two,c,⟨_,e1⟩,d,⟨_,e2⟩,f,⟨_,e3⟩,rest⟩ := front
  subst f d c
  have x := (BankObserved.header two).2
  have y := (BankObserved.header one).2
  subst b a
  have same : u = s := by
    simp [loadU32,rawLoadU32,loadU8,rawLoadU8,Owner.check,require_ok_iff] at rest
    grind
  subst u
  exact keysFrame space lookup

end Program.BankSampleScratch
