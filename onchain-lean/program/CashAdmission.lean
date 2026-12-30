import CashAccountsRead

namespace Program.CashAdmission
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead

variable {s t : SvmState} {p : Slots} {r : Runtime} {y : Rows}

theorem bindStep (m : Image s p.m y.m) (sz : y.m.data.length = 1698)
    (d : Address.Stored s (AccountView.keyPtr p.d) y.d.account.key) :
    bindDomain p s = .ok () t ↔ key y.m 10 = y.d.account.key ∧ t = s := by
  rw [bindDomain,requireKeyEq_ok_iff]
  exact and_congr (linked m d 10 (by omega)) Iff.rfl

theorem last (h : Images s p r y) (fr : Frame s t 296)
    (room : 424 ≤ s.stackSp.toNat)
    (addr : CashVaultGate.Answers t p.auth p.mint p.pid (AccountView.dataPtr p.d) r y.d y.mint) :
    Spec t ((do Cash.classic p.tok p.mint;checkTokens p;keys p) t) 128
      (CashToken.Classic r y.tok y.mint ∧ Tokens y ∧ CashVaultGate.Allowed r y.d y.mint y.auth y.v) := by
  have lev := fr.level
  have ex : t.readU8 (p.tok+ABI.accIsExecutableOffset) ≠ 0 ↔ y.tok.executable = true := by
    rw [SvmState.readU8,fr.keep _ h.flag]
    exact h.exec
  have tm := OwnerAdmission.metaAfter h.token (below fr) (by omega)
  have am := OwnerAdmission.metaAfter h.authority (below fr) (by omega)
  have mint := after h.mint fr
  have v := after h.v fr
  have w := after h.w fr
  apply before (fun _ => CashToken.classic mint h.fs tm h.canonical ex)
  apply before (fun _ => tokens (p := p) (y := y) v w h.vs h.ws tm.address mint.info.address
    am.address (keyAfter h.owner.address fr))
  exact CashVaultGate.checked (a := y.auth) (v := y.v) (after h.d fr) h.ds am.marker am.address
    v.info.address mint.info.address (by omega) addr

theorem checked (h : Images s p r y) (adr : Responses s p r y) (room : 424 ≤ s.stackSp.toNat) :
    Spec s (inspect p s) 424 (Allowed r y) := by
  have sign : Spec s (signer p s) 0 (y.o.signer = true) := asSpec (fun _ => signed h)
  refine combine (b := 424) sign ?_
  intro t ok _
  obtain ⟨sig,same⟩ := (signed h).mp ok
  subst t
  have domain := CashPrincipal.domainStep h.d h.ds h.id (by omega) adr.d
  refine combine (b := 336) domain ?_
  intro u first fr
  have top := fr.level
  have m := after h.m fr
  have view : OwnerMargin.View u p.o p.m p.pid r y.o y.m :=
    ⟨h.ms,m.bytes,by omega,m.above,m.writable,keyAfter h.id fr,
      (keyAfter h.owner.address fr).bytes.data,m.info,adr.m u first⟩
  refine combine (b := 232) (CashPrincipal.marginStep view sig) ?_
  intro v second fv
  have g := compose fr fv
  have lev := g.level
  have d := keyAfter h.d.info.address g
  apply before (fun _ => bindStep (p := p) (y := y) (after h.m g) h.ms d)
  refine combine (b := 128) (CashLedgerGate.checked (d := y.d) (after h.l g) h.ls d
    (keyAfter h.id g) (by omega) (adr.l u first v second)) ?_
  intro w third fw
  exact last h (compose g fw) room (adr.keys u first v second w third)

end Program.CashAdmission
